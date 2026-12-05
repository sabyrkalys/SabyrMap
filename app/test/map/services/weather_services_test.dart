import 'dart:convert';
import 'dart:ui' as ui;

import 'package:app/map/services/open_meteo_service.dart';
import 'package:app/map/services/rainviewer_service.dart';
import 'package:app/map/services/weather_tile_mask_proxy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  test('RainViewerService resolves latest radar template and caches within TTL', () async {
    var calls = 0;
    var now = DateTime.utc(2026, 12, 4, 18, 0);
    final service = RainViewerService(
      httpClient: MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'host': 'https://tilecache.rainviewer.com',
            'radar': {
              'past': [
                {'path': '/v2/radar/old'},
                {'path': '/v2/radar/latest123'},
              ],
            },
          }),
          200,
        );
      }),
      now: () => now,
    );

    final first = await service.latestRadarTileUrlTemplate();
    expect(first, 'https://tilecache.rainviewer.com/v2/radar/latest123/256/{z}/{x}/{y}/2/1_1.png');
    expect((await service.radarTileUrlTemplates()).map((url) => Uri.parse(url).pathSegments[2]), ['old', 'latest123']);
    expect(calls, 1);

    now = now.add(const Duration(minutes: 2));
    final second = await service.latestRadarTileUrlTemplate();
    expect(second, first);
    expect((await service.radarTileUrlTemplates()).map((url) => Uri.parse(url).pathSegments[2]), ['old', 'latest123']);
    expect(calls, 1);

    now = now.add(const Duration(minutes: 5));
    await service.latestRadarTileUrlTemplate();
    expect(calls, 2);
  });

  test('RainViewerService throws RainViewerException on HTTP error', () async {
    final service = RainViewerService(httpClient: MockClient((_) async => http.Response('', 503)));
    await expectLater(service.latestRadarTileUrlTemplate(), throwsA(isA<RainViewerException>()));
  });

  test('OpenMeteoService parses current weather details', () async {
    final service = OpenMeteoService(
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 14.5,
              'apparent_temperature': 13.0,
              'relative_humidity_2m': 72,
              'precipitation': 0.2,
              'cloud_cover': 60,
              'surface_pressure': 1013.25,
              'wind_speed_10m': 4.2,
              'wind_direction_10m': 180,
            },
          }),
          200,
        ),
      ),
    );

    final info = await service.fetchCurrent(55.75, 37.61);
    expect(info, isNotNull);
    expect(info!.temperatureC, 14.5);
    expect(info.apparentTemperatureC, 13.0);
    expect(info.humidityPercent, 72);
    expect(info.precipitationMm, 0.2);
    expect(info.cloudCoverPercent, 60);
    expect(info.pressureMmHg, 760);
    expect(info.windSpeedMs, 4.2);
    expect(info.windDirectionLabel, 'Ю');
  });

  test('WeatherTileMaskProxy follows short pans at field zoom and wraps the antimeridian', () {
    final proxy = WeatherTileMaskProxy();
    addTearDown(proxy.dispose);
    expect(proxy.updateMask(const [LatLng(50, 30)], 16), isTrue);
    expect(proxy.updateMask(const [LatLng(50, 30.00001)], 16), isFalse);
    expect(proxy.updateMask(const [LatLng(50, 30.0005)], 16), isTrue);
    expect(proxy.updateMask(const [LatLng(50, 30.0005)], 16.5), isTrue);
    proxy.updateMask(const [LatLng(0, 179.99999)], 12);
    expect(proxy.circlesForTile(12, 0, 2048).single.center.dx, closeTo(0, 1));
  });

  test('WeatherTileMaskProxy serves masked PNG only near mask centers', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Build a solid red 256x256 PNG as fake upstream tile.
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, const ui.Rect.fromLTWH(0, 0, 256, 256));
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 256, 256), ui.Paint()..color = const ui.Color(0xFFFF0000));
    final img = await recorder.endRecording().toImage(256, 256);
    final redPng = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    img.dispose();

    var upstreamCalls = 0;
    final proxy = WeatherTileMaskProxy(
      httpClient: MockClient((_) async {
        upstreamCalls++;
        return http.Response.bytes(redPng, 200);
      }),
    );
    addTearDown(proxy.dispose);

    // Center at (0, 0) -> at z=1, tile (1, 0) is [0..180, 0..85] so (0, 0) is at bottom-left (0, 256).
    // Tile (0, 1) is [-180..0, -85..0] -> touches (0, 0) at top-right (256, 0).
    // At z=4, tile (0, 0) is far away in the Pacific/Alaska and has no centers.
    expect(proxy.updateMask([const LatLng(0, 0)], 4), isTrue);
    expect(proxy.updateMask([const LatLng(0, 0)], 4), isFalse);

    final template = await proxy.proxiedTileUrl('weather-radar', 'https://example.com/{z}/{x}/{y}.png');
    expect(template, contains('127.0.0.1'));
    final farBytes = await proxy.renderTile('weather-radar', 4, 0, 0);
    expect(farBytes, isNotNull);
    expect(upstreamCalls, 0);

    // Tile at z=4, x=8, y=8 has top-left at (0, 0).
    final nearBytes = await proxy.renderTile('weather-radar', 4, 8, 8);
    expect(nearBytes, isNotNull);
    expect(upstreamCalls, 1);

    final codec = await ui.instantiateImageCodec(nearBytes!);
    final decoded = (await codec.getNextFrame()).image;
    final pixels = (await decoded.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    decoded.dispose();
    // Top-left pixel (0, 0) is at the center -> opaque red; bottom-right (255, 255) is outside radius -> transparent.
    expect(pixels.getUint8(3), greaterThan(200));
    expect(pixels.getUint8((255 * 256 + 255) * 4 + 3), 0);
  });
}
