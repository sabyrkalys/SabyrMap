import 'package:app/map/point_info_data.dart';
import 'package:app/maps/dem/dem_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabyrmap/map');
  const point = LatLng(52.52, 13.405);
  final now = DateTime.utc(2026, 12, 4, 9);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('sun events use the post-transition zone offset even when opened before the clock change', () {
    final rows = pointInfoSunRows(point, DateTime.utc(2026, 3, 29, 0, 30), deviceOffset: const Duration(hours: 3));
    expect(rows, hasLength(2));
    expect(rows.last.offset, const Duration(hours: 2));
    expect(rows.first.sunrise!.hour - rows.last.sunrise!.hour, 1);
    expect(rows.first.sunrise!.minute, rows.last.sunrise!.minute);
  });
  test('identical device and point offsets do not duplicate the sun row', () {
    expect(pointInfoSunRows(point, now, deviceOffset: const Duration(hours: 1)), hasLength(1));
  });
  test('native magnetic field uses the selected point, its terrain height and requested date', () async {
    MethodCall? request;
    messenger.setMockMethodCallHandler(channel, (call) async {
      request = call;
      return {'declination': 4.4, 'strength': 50123.8};
    });
    final data = await PointInfoEnvironment.load(
      point,
      now,
      terrainAt: () async => const TerrainSample(elevationMeters: 99, slopePercent: 1),
    );
    expect(request!.method, 'getMagneticField');
    expect(request!.arguments, {
      'latitude': point.latitude,
      'longitude': point.longitude,
      'altitude': 99.0,
      'time': now.millisecondsSinceEpoch,
    });
    expect(data.declination, 4.4);
    expect(data.fieldStrength, 50123.8);
    expect(data.terrain.elevationMeters, 99);
    expect(data.terrain.slopePercent, 1);
  });
  test('missing native channel and unavailable terrain retain WMM and unknown height', () async {
    final data = await PointInfoEnvironment.load(point, now, terrainAt: () async => throw const FormatException());
    final expected = PointInfoEnvironment.fallback(point, now);
    expect(data.declination, expected.declination);
    expect(data.fieldStrength, greaterThan(0));
    expect(data.terrain.elevationMeters, isNull);
    expect(data.terrain.slopePercent, isNull);
  });
  test('invalid platform field does not replace a valid offline solution', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => {'declination': double.nan, 'strength': -1});
    final data = await PointInfoEnvironment.load(point, now);
    expect(data.declination.isFinite, isTrue);
    expect(data.fieldStrength, greaterThan(0));
  });
}
