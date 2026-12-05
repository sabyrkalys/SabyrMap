import 'dart:convert';

import 'package:http/http.dart' as http;

class RainViewerException implements Exception {
  const RainViewerException(this.message);

  final String message;

  @override
  String toString() => 'RainViewerException: $message';
}

/// Resolves the public RainViewer radar history.
class RainViewerService {
  RainViewerService({
    http.Client? httpClient,
    Uri? indexUrl,
    DateTime Function()? now,
    Duration cacheTtl = const Duration(minutes: 5),
  }) : _http = httpClient ?? http.Client(),
       _indexUrl = indexUrl ?? Uri.parse('https://api.rainviewer.com/public/weather-maps.json'),
       _now = now ?? DateTime.now,
       _cacheTtl = cacheTtl;

  final http.Client _http;
  final Uri _indexUrl;
  final DateTime Function() _now;
  final Duration _cacheTtl;

  List<String>? _cachedFramePaths;
  DateTime? _cachedAt;

  Future<String> latestRadarTileUrlTemplate({int colorScheme = 2, String options = '1_1'}) async =>
      (await radarTileUrlTemplates(colorScheme: colorScheme, options: options)).last;

  /// Observations only, oldest first. No synthetic or forecast frames.
  Future<List<String>> radarTileUrlTemplates({int colorScheme = 2, String options = '1_1'}) async => [
    for (final path in await _radarFramePaths()) '$path/256/{z}/{x}/{y}/$colorScheme/$options.png',
  ];

  Future<List<String>> _radarFramePaths() async {
    final cached = _cachedFramePaths;
    final cachedAt = _cachedAt;
    if (cached != null && cachedAt != null && _now().difference(cachedAt) < _cacheTtl) {
      return cached;
    }

    final http.Response response;
    try {
      response = await _http.get(_indexUrl).timeout(const Duration(seconds: 10));
    } catch (_) {
      if (cached != null) return cached;
      throw const RainViewerException('Не удалось подключиться к радару осадков RainViewer');
    }

    if (response.statusCode != 200) {
      if (cached != null) return cached;
      throw RainViewerException('Радар осадков RainViewer недоступен (${response.statusCode})');
    }

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final host = (decoded['host'] as String?)?.trim();
      final radar = decoded['radar'] as Map<String, dynamic>?;
      final past = radar?['past'] as List<dynamic>?;
      final paths = <String>{
        for (final frame in past ?? const [])
          if (frame is Map)
            if (frame['path'] case final String path when path.startsWith('/')) path,
      };
      if (paths.isEmpty) throw const FormatException('Missing radar.past[].path');
      final base = (host == null || host.isEmpty) ? 'https://tilecache.rainviewer.com' : host;
      final frames = [for (final path in paths) '$base$path'];
      _cachedFramePaths = frames;
      _cachedAt = _now();
      return frames;
    } catch (_) {
      if (cached != null) return cached;
      throw const RainViewerException('Некорректный ответ радара осадков RainViewer');
    }
  }
}
