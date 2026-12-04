import 'dart:math';

import 'package:app/landmarks/composite/distance/haversine.dart';
import 'package:app/landmarks/composite/statistics/composite_calculator.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/shape_style.dart';
import 'package:app/navigation/measure/measure_calculator.dart';

/// Как объект рисуется на карте: точка (значок или кружок), линия,
/// заливка с контуром, подпись.
enum FeatureRole { point, line, fill, label, trackTime, trackEvent, measurementArrow }

enum TrackMapEvent { minimumElevation, maximumElevation, maximumSpeed, pause }

/// Метки → GeoJSON для карты. Чистые функции: карта отдаёт результат в
/// источник MapLibre как есть.
///
/// У каждого объекта в `properties`:
/// - `path` — путь метки (у объекта внутри `.ldk` — [LandmarkItem.nestedPath]),
///   по нему нажатие на карте находит метку;
/// - `type` — [LandmarkType.name], `role` — [FeatureRole.name];
/// - `name`, `color` (`#RRGGBB`, если задан), `icon`, `user_icon`, `kind`;
/// - у точки внутри набора, маршрута, трека — `index` (номер точки);
/// - у текста — `text`, `text_size`, `rotation`; у круга — `radius`.
///
/// Decision: координаты в GeoJSON — `[долгота, широта]`; кольца
/// многоугольника замкнуты (первая точка повторена в конце), как требует
/// формат; контур короче трёх точек заливкой не рисуется — только линией.
abstract final class LandmarkFeatures {
  /// Сколько вершин у многоугольника круга.
  static const int circleVertices = 64;

  static const double _earthRadiusMeters = 6371008.8;

  /// Объекты метки [object] с путём [path]; у файла меток — объекты внутри
  /// с путями [LandmarkItem.nestedPath].
  static List<Map<String, dynamic>> of(String path, LandmarkObject object) {
    if (object is LdkFileObject) {
      return [for (final (i, child) in object.objects.indexed) ...of(LandmarkItem.nestedPath(path, i), child)];
    }
    final base = _properties(path, object);
    Map<String, dynamic> feature(
      Map<String, dynamic> geometry,
      FeatureRole role, [
      Map<String, dynamic> extra = const {},
    ]) => {
      'type': 'Feature',
      'geometry': geometry,
      'properties': {...base, 'role': role.name, ...extra},
    };
    List<Map<String, dynamic>> points(List<WaypointObject> waypoints) => [
      for (final (i, w) in waypoints.indexed)
        feature(_point(w.location), FeatureRole.point, {
          'index': i,
          if (w.userMetadata.name case final name?) 'name': name,
          if (w.userMetadata.colorValue case final color?) 'color': _hex(color),
        }),
    ];

    return switch (object) {
      WaypointObject(:final location) => [feature(_point(location), FeatureRole.point)],
      SetObject(:final waypoints) => points(waypoints),
      RouteObject(:final waypoints) => [
        if (waypoints.length >= 2) feature(_line([for (final w in waypoints) w.location]), FeatureRole.line),
        ...points(waypoints),
      ],
      TrackObject(:final segments, :final waypoints) => [
        for (final s in segments)
          if (s.locations.length >= 2)
            feature(_isMeasurement(object) ? _measurementLine(s.locations) : _line(s.locations), FeatureRole.line, {
              if (s.userMetadata.colorValue case final color?) 'color': _hex(color),
            }),
        ...points(waypoints),
        if (_isMeasurement(object)) ..._measurementFeatures(object, feature),
        if (!_isMeasurement(object))
          for (final (location, role, properties) in _trackAnnotations(segments))
            feature(_point(location), role, properties),
      ],
      AreaObject(:final polygons) => [
        for (final polygon in polygons)
          if (CompositeCalculator.isClosed(object) && polygon.outline.length >= 3)
            feature(_polygon([polygon.outline, ...polygon.holes]), FeatureRole.fill)
          else if (polygon.outline.length >= 2)
            feature(_line(polygon.outline), FeatureRole.line),
      ],
      CircleObject(:final center, :final radiusMeters) => [
        feature(_polygon([circleOutline(center, radiusMeters)]), FeatureRole.fill, {'radius': radiusMeters}),
      ],
      TextObject(:final location, :final text) => [
        if (ShapeStyle.fromMetadata(object.userMetadata).showsPoint) feature(_point(location), FeatureRole.point),
        if (ShapeStyle.fromMetadata(object.userMetadata).showsName)
          feature(_point(location), FeatureRole.label, {
            'text': text,
            'text_anchor': ShapeStyle.fromMetadata(object.userMetadata).anchor,
            'text_point': ShapeStyle.fromMetadata(object.userMetadata).showsPoint,
            'text_default_name': ShapeStyle.fromMetadata(object.userMetadata).placement == TextPlacement.defaults,
            if (object.userMetadata.entries[TextObject.textSizeKey] case final num size) 'text_size': size,
            if (object.userMetadata.entries[TextObject.rotationKey] case final num rotation) 'rotation': rotation,
          }),
      ],
      _ => const [],
    };
  }

  static bool _isMeasurement(LandmarkObject object) =>
      object.userMetadata.entries['measurement_mode'] == 'distance' || object.userMetadata.entries['measurement_mode'] == 'slope';

  static Map<String, dynamic> _measurementLine(List<LandmarkLocation> points) {
    final lines = <List<List<double>>>[];
    var current = <List<double>>[];
    for (final p in points) {
      if (current.isNotEmpty && (current.last[0] - p.longitude).abs() > 180) {
        final a = current.last;
        final boundary = a[0] > 0 ? 180.0 : -180.0;
        final adjusted = p.longitude + (boundary > 0 ? 360 : -360);
        final fraction = adjusted == a[0] ? 0 : (boundary - a[0]) / (adjusted - a[0]);
        final latitude = a[1] + fraction * (p.latitude - a[1]);
        current.add([boundary, latitude]); lines.add(current);
        current = [[-boundary, latitude]];
      }
      current.add([p.longitude, p.latitude]);
    }
    lines.add(current);
    return lines.length == 1 ? {'type': 'LineString', 'coordinates': current} : {'type': 'MultiLineString', 'coordinates': lines};
  }

  static List<Map<String, dynamic>> _measurementFeatures(
    TrackObject object,
    Map<String, dynamic> Function(Map<String, dynamic>, FeatureRole, [Map<String, dynamic>]) feature,
  ) {
    final mode = object.userMetadata.entries['measurement_mode'];
    final vertices = <LandmarkLocation>{};
    final result = <Map<String, dynamic>>[];
    for (final segment in object.segments) {
      vertices.addAll(segment.locations);
      if (segment.locations.length < 2) continue;
      final a = segment.locations.first, b = segment.locations.last;
      final measured = MeasureCalculator.buildSegments([a, b], ellipsoidal: mode == 'distance').single;
      final delta = (b.longitude - a.longitude + 540) % 360 - 180;
      final middle = LandmarkLocation(
        latitude: (a.latitude + b.latitude) / 2,
        longitude: (a.longitude + delta / 2 + 540) % 360 - 180,
      );
      // The reference places the direction head beyond the centred label,
      // three quarters along the line, so the text halo cannot cover it.
      if (mode == 'distance') {
        final arrow = LandmarkLocation(
          latitude: a.latitude + (b.latitude - a.latitude) * .75,
          longitude: (a.longitude + delta * .75 + 540) % 360 - 180,
        );
        result.add(feature(_point(arrow), FeatureRole.measurementArrow, {
          'measurement_mode': mode,
          'color': _hex(segment.userMetadata.colorValue ?? measured.segmentColor),
          'measurement_bearing': measured.azimuthDeg,
        }));
      }
      result.add(
        feature(_point(middle), FeatureRole.label, {
          'measurement_mode': mode,
          'color': _hex(segment.userMetadata.colorValue ?? measured.segmentColor),
          'measurement_distance': measured.distanceMeters,
          'measurement_bearing': measured.azimuthDeg,
          if (mode == 'distance') 'rotation': measured.azimuthDeg % 180 - 90,
          'measurement_latitude': a.latitude,
          'measurement_longitude': a.longitude,
          if (measured.slopePercent case final slope?) 'measurement_slope': slope,
          'text_size': 12,
        }),
      );
    }
    for (final point in vertices) {
      result.add(feature(_point(point), FeatureRole.point, {'name': '', 'color': '#FFFFFF'}));
    }
    return result;
  }

  static Iterable<(LandmarkLocation, FeatureRole, Map<String, dynamic>)> _trackAnnotations(
    List<TrackSegment> segments,
  ) sync* {
    (LandmarkLocation, int)? start;
    (LandmarkLocation, int)? end;
    (LandmarkLocation, int)? low;
    (LandmarkLocation, int)? high;
    (LandmarkLocation, double)? fastest;

    (LandmarkLocation, FeatureRole, Map<String, dynamic>) event(
      LandmarkLocation location,
      TrackMapEvent kind,
      num value,
    ) => (location, FeatureRole.trackEvent, {'event': kind.name, 'value': value});

    for (final segment in segments) {
      LandmarkLocation? previous;
      int? previousTime;
      // Недвижущийся отрезок должен оставаться рядом с первой точкой,
      // иначе медленное движение по треку выглядело бы как остановка.
      LandmarkLocation? pauseStart;
      int? pauseTime;
      for (final location in segment.locations) {
        final time = CompositeCalculator.timeOf(location);
        final hasTime = time != null && time.abs() <= 8640000000000000;
        if (hasTime) {
          start ??= (location, time);
          end = (location, time);
        }
        if (location.valueOf(LocationValueType.elevation)?.value case final int elevation) {
          if (low == null || elevation < low.$2) low = (location, elevation);
          if (high == null || elevation > high.$2) high = (location, elevation);
        }
        if (hasTime && previousTime != null && previous != null && time > previousTime) {
          final speed = Haversine.distance(previous, location) * 1000 / (time - previousTime);
          if (speed.isFinite && speed > (fastest?.$2 ?? 0)) fastest = (location, speed);
          if (Haversine.distance(pauseStart ?? previous, location) > 10) {
            if (pauseStart != null && pauseTime != null && previousTime - pauseTime >= 60000) {
              yield event(pauseStart, TrackMapEvent.pause, previousTime - pauseTime);
            }
            pauseStart = null;
            pauseTime = null;
          } else {
            pauseStart ??= previous;
            pauseTime ??= previousTime;
          }
        } else {
          pauseStart = null;
          pauseTime = null;
        }
        previous = location;
        previousTime = hasTime ? time : null;
      }
      if (pauseStart != null && pauseTime != null && previousTime != null && previousTime - pauseTime >= 60000) {
        yield event(pauseStart, TrackMapEvent.pause, previousTime - pauseTime);
      }
    }

    if (start != null) yield (start.$1, FeatureRole.trackTime, {'time': start.$2});
    if (end != null && end != start) yield (end.$1, FeatureRole.trackTime, {'time': end.$2});
    if (low != null && high != null && low.$2 != high.$2) {
      yield event(low.$1, TrackMapEvent.minimumElevation, low.$2 / 1000);
      yield event(high.$1, TrackMapEvent.maximumElevation, high.$2 / 1000);
    }
    if (fastest != null) yield event(fastest.$1, TrackMapEvent.maximumSpeed, fastest.$2);
  }

  /// `FeatureCollection` из объектов [features].
  static Map<String, dynamic> collection(Iterable<Map<String, dynamic>> features) => {
    'type': 'FeatureCollection',
    'features': features.toList(),
  };

  /// Окружность радиуса [radiusMeters] вокруг [center] на сфере —
  /// [circleVertices] точек по часовой от севера.
  static List<LandmarkLocation> circleOutline(LandmarkLocation center, double radiusMeters) {
    final lat = center.latitude * pi / 180;
    final lon = center.longitude * pi / 180;
    final d = radiusMeters / _earthRadiusMeters;
    return [
      for (var i = 0; i < circleVertices; i++)
        () {
          final bearing = 2 * pi * i / circleVertices;
          final lat2 = asin(sin(lat) * cos(d) + cos(lat) * sin(d) * cos(bearing));
          final lon2 = lon + atan2(sin(bearing) * sin(d) * cos(lat), cos(d) - sin(lat) * sin(lat2));
          return LandmarkLocation(latitude: lat2 * 180 / pi, longitude: ((lon2 * 180 / pi) + 540) % 360 - 180);
        }(),
    ];
  }

  static Map<String, dynamic> _properties(String path, LandmarkObject object) {
    final m = object.userMetadata;
    return {
      'path': path,
      'type': object.type.name,
      if (object is WaypointObject && m.waypointPhoto?.isNotEmpty == true) 'waypoint_photo': true,
      if (object is WaypointObject && m.waypointAudio?.isNotEmpty == true) 'waypoint_audio': true,
      if (m.name case final name?) 'name': name,
      if (m.colorValue case final color?) 'color': _hex(color),
      if (m.iconId case final icon?) 'icon': icon,
      if (m.userIcon case final icon?) 'user_icon': icon,
      if (m.kind case final kind?) 'kind': kind,
      if (object is AreaObject || object is CircleObject)
        'fill_opacity': ShapeStyle.fromMetadata(m).fill == ShapeFill.solid ? 1.0 : .2,
      if (object is AreaObject || object is CircleObject || object is TextObject)
        if (m.colorValue case final color?) 'color_opacity': (color >>> 24) / 255,
    };
  }

  static List<double> _coord(LandmarkLocation l) => [l.longitude, l.latitude];

  static Map<String, dynamic> _point(LandmarkLocation l) => {'type': 'Point', 'coordinates': _coord(l)};

  static Map<String, dynamic> _line(List<LandmarkLocation> ls) => {
    'type': 'LineString',
    'coordinates': [for (final l in ls) _coord(l)],
  };

  static Map<String, dynamic> _polygon(List<List<LandmarkLocation>> rings) => {
    'type': 'Polygon',
    'coordinates': [
      for (final ring in rings)
        if (ring.isNotEmpty) [for (final l in ring) _coord(l), _coord(ring.first)],
    ],
  };

  static String _hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
