import 'dart:convert';

import 'package:http/http.dart' as http;

/// Current weather snapshot for a map point from Open-Meteo.
class WeatherInfo {
  const WeatherInfo({
    required this.temperatureC,
    this.apparentTemperatureC,
    this.humidityPercent,
    this.precipitationMm,
    this.cloudCoverPercent,
    this.pressureHpa,
    this.windSpeedMs,
    this.windDirectionDeg,
  });

  final double temperatureC;
  final double? apparentTemperatureC;
  final int? humidityPercent;
  final double? precipitationMm;
  final int? cloudCoverPercent;
  final double? pressureHpa;
  final double? windSpeedMs;
  final int? windDirectionDeg;

  int? get pressureMmHg => pressureHpa == null ? null : (pressureHpa! * 0.750062).round();

  String get windDirectionLabel {
    final deg = windDirectionDeg;
    if (deg == null) return '';
    const dirs = ['С', 'СВ', 'В', 'ЮВ', 'Ю', 'ЮЗ', 'З', 'СЗ'];
    final index = ((deg % 360 + 360) % 360 / 45).round() % 8;
    return dirs[index];
  }
}

/// Fetches free, keyless weather details for a coordinate via Open-Meteo.
class OpenMeteoService {
  OpenMeteoService({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  Future<WeatherInfo?> fetchCurrent(double latitude, double longitude) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(4),
      'longitude': longitude.toStringAsFixed(4),
      'current':
          'temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,cloud_cover,surface_pressure,wind_speed_10m,wind_direction_10m',
      'wind_speed_unit': 'ms',
    });

    final http.Response response;
    try {
      response = await _http.get(uri).timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
    if (response.statusCode != 200) return null;

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final current = decoded['current'] as Map<String, dynamic>?;
      if (current == null) return null;
      final temp = (current['temperature_2m'] as num?)?.toDouble();
      if (temp == null) return null;
      return WeatherInfo(
        temperatureC: temp,
        apparentTemperatureC: (current['apparent_temperature'] as num?)?.toDouble(),
        humidityPercent: (current['relative_humidity_2m'] as num?)?.round(),
        precipitationMm: (current['precipitation'] as num?)?.toDouble(),
        cloudCoverPercent: (current['cloud_cover'] as num?)?.round(),
        pressureHpa: (current['surface_pressure'] as num?)?.toDouble(),
        windSpeedMs: (current['wind_speed_10m'] as num?)?.toDouble(),
        windDirectionDeg: (current['wind_direction_10m'] as num?)?.round(),
      );
    } catch (_) {
      return null;
    }
  }
}
