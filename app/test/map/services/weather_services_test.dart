import 'dart:convert';

import 'package:app/map/services/open_meteo_service.dart';
import 'package:app/map/services/rainviewer_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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
    expect(calls, 1);

    now = now.add(const Duration(minutes: 2));
    final second = await service.latestRadarTileUrlTemplate();
    expect(second, first);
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
}
