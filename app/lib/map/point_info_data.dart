import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../geo/point_time_zone.dart';
import '../geo/sun_times.dart';

import '../geo/wmm.dart';
import '../maps/dem/dem_manager.dart';

class PointInfoEnvironment {
  const PointInfoEnvironment({
    required this.declination,
    required this.fieldStrength,
    this.terrain = const TerrainSample(),
  });
  final double declination, fieldStrength;
  final TerrainSample terrain;

  factory PointInfoEnvironment.fallback(LatLng point, DateTime now, {TerrainSample terrain = const TerrainSample()}) {
    final field = magneticField(
      point.latitude,
      point.longitude,
      decimalYear: decimalYear(now.toUtc()),
      altitudeKm: (terrain.elevationMeters ?? 0) / 1000,
    );
    return PointInfoEnvironment(declination: field.declination, fieldStrength: field.strength, terrain: terrain);
  }

  static Future<PointInfoEnvironment> load(
    LatLng point,
    DateTime now, {
    Future<TerrainSample> Function()? terrainAt,
  }) async {
    TerrainSample terrain;
    try {
      terrain = await terrainAt?.call() ?? const TerrainSample();
    } catch (_) {
      terrain = const TerrainSample();
    }
    final fallback = PointInfoEnvironment.fallback(point, now, terrain: terrain);
    try {
      final field = await const MethodChannel('sabyrmap/map').invokeMapMethod<String, dynamic>('getMagneticField', {
        'latitude': point.latitude,
        'longitude': point.longitude,
        'altitude': terrain.elevationMeters ?? 0.0,
        'time': now.millisecondsSinceEpoch,
      });
      final d = field?['declination'], f = field?['strength'];
      if (d is num && f is num && d.isFinite && f.isFinite && f > 0) {
        return PointInfoEnvironment(declination: d.toDouble(), fieldStrength: f.toDouble(), terrain: terrain);
      }
    } on PlatformException {
      // Keep offline WMM when a platform cannot provide its magnetic model.
    } on MissingPluginException {
      // Desktop and host tests do not have the Android channel.
    }
    return fallback;
  }
}

class PointInfoSunRow {
  const PointInfoSunRow(this.sunrise, this.sunset, this.offset);
  final DateTime? sunrise, sunset;
  final Duration offset;
}

/// The selected point's calendar date; each event uses the offset in force at
/// that instant, including a daylight-saving transition earlier that morning.
List<PointInfoSunRow> pointInfoSunRows(LatLng point, DateTime now, {Duration? deviceOffset}) {
  final zone = pointTimeZone(point.latitude, point.longitude);
  final atPoint = tz.TZDateTime.from(now.toUtc(), zone);
  final events = sunTimes(point.latitude, point.longitude, atPoint);
  DateTime? device(DateTime? event) => deviceOffset != null ? event?.add(deviceOffset) : event?.toLocal();
  DateTime? local(DateTime? event) => event == null ? null : tz.TZDateTime.from(event, zone);
  final deviceRise = device(events.sunrise), deviceSet = device(events.sunset);
  final pointRise = local(events.sunrise), pointSet = local(events.sunset);
  final first = PointInfoSunRow(
    deviceRise,
    deviceSet,
    deviceOffset ?? deviceSet?.timeZoneOffset ?? deviceRise?.timeZoneOffset ?? now.timeZoneOffset,
  );
  final second = PointInfoSunRow(
    pointRise,
    pointSet,
    pointSet?.timeZoneOffset ?? pointRise?.timeZoneOffset ?? atPoint.timeZoneOffset,
  );
  return [first, if (first.offset != second.offset) second];
}
