import 'dart:convert';

import 'package:http/http.dart' as http;

class RainViewerException implements Exception {
  const RainViewerException(this.message);

  final String message;

  @override
  String toString() => 'RainViewerException: $message';
}

/// Resolves the latest public RainViewer precipitation radar tile URL template.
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

  String? _cachedTemplate;
  DateTime? _cachedAt;

  Future<String> latestRadarTileUrlTemplate({int colorScheme = 2, String options = '1_1'}) async {
    final cached = _cachedTemplate;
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
      final latest = past != null && past.isNotEmpty ? past.last as Map<String, dynamic> : null;
      final path = (latest?['path'] as String?)?.trim();
      if (path == null || path.isEmpty) {
        throw const FormatException('Missing radar.past[].path');
      }
      final base = (host == null || host.isEmpty) ? 'https://tilecache.rainviewer.com' : host;
      final template = '$base$path/256/{z}/{x}/{y}/$colorScheme/$options.png';
      _cachedTemplate = template;
      _cachedAt = _now();
      return template;
    } catch (_) {
      if (cached != null) return cached;
      throw const RainViewerException('Некорректный ответ радара осадков RainViewer');
    }
  }
}
