import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:maplibre_gl/maplibre_gl.dart';

/// Local loopback HTTP proxy that clips weather raster tiles to circular areas
/// around landmarks, the target, and the map crosshair.
class WeatherTileMaskProxy {
  WeatherTileMaskProxy({
    http.Client? httpClient,
    this.screenRadiusDp = 88.0,
    int maxCachedTiles = 256,
  }) : _http = httpClient ?? http.Client(),
       _maxCachedTiles = maxCachedTiles;

  static const int tileSize = 256;
  static const double maxRadiusMeters = 50000.0;
  static const double minRadiusPx = 1.0;

  final http.Client _http;
  final double screenRadiusDp;
  final int _maxCachedTiles;

  HttpServer? _server;
  Future<void>? _starting;
  final Map<String, String> _upstreamTemplates = {};
  final LinkedHashMap<String, Uint8List> _upstreamCache = LinkedHashMap();
  final Map<String, Future<Uint8List?>> _inFlight = {};

  List<LatLng> _centers = const [];
  double _cameraZoom = 10.0;
  int _revision = 0;
  Uint8List? _transparentTilePng;

  int get revision => _revision;

  Future<void> ensureStarted() {
    if (_server != null) return Future.value();
    return _starting ??= () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      server.listen(_handleRequest);
    }();
  }

  Future<void> dispose() async {
    final server = _server;
    _server = null;
    _starting = null;
    if (server != null) await server.close(force: true);
  }

  /// Updates the active mask centers and camera zoom. Returns `true` if the
  /// mask changed enough that weather overlays should refresh.
  bool updateMask(List<LatLng> centers, double cameraZoom) {
    final quantizedZoom = (cameraZoom * 4).round() / 4;
    final worldSize = 512 * math.pow(2, quantizedZoom);
    if (_cameraZoom == quantizedZoom && _sameCenters(_centers, centers, worldSize: worldSize)) {
      return false;
    }
    _centers = List.unmodifiable(centers);
    _cameraZoom = quantizedZoom;
    _revision++;
    return true;
  }

  Future<String> proxiedTileUrl(String sourceId, String upstreamTemplate) async {
    await ensureStarted();
    _upstreamTemplates[sourceId] = upstreamTemplate;
    return 'http://127.0.0.1:${_server!.port}/tile/$sourceId/{z}/{x}/{y}.png?rev=$_revision';
  }

  /// Computes local tile circles (in 0..256 tile pixel coordinates) for [z]/[x]/[y].
  List<Rect> circlesForTile(int z, int x, int y) {
    if (_centers.isEmpty) return const [];
    final worldSize = tileSize * (1 << z).toDouble();
    final circles = <Rect>[];
    for (final center in _centers) {
      final cosLat = math.cos(center.latitude * math.pi / 180.0).abs().clamp(0.01, 1.0);
      final metersPerPixelAtCamera = 78271.51696 * cosLat / math.pow(2.0, _cameraZoom);
      final metersPerPixelAtTile = 156543.03392 * cosLat / (1 << z);
      final radiusMeters = math.min(maxRadiusMeters, screenRadiusDp * metersPerPixelAtCamera);
      final radiusPx = (radiusMeters / metersPerPixelAtTile).clamp(minRadiusPx, 512.0);
      final centerX = _worldX(center.longitude) * worldSize;
      final tileX = (x + 0.5) * tileSize;
      final lx = centerX - ((centerX - tileX) / worldSize).round() * worldSize - x * tileSize;
      final ly = _worldY(center.latitude) * worldSize - y * tileSize;
      final dx = lx - lx.clamp(0, tileSize);
      final dy = ly - ly.clamp(0, tileSize);
      // A square bounds test alone would fetch tiles that only touch the corner
      // of a circle's bounding box, even though they have no weather to draw.
      if (dx * dx + dy * dy <= radiusPx * radiusPx) {
        circles.add(Rect.fromCircle(center: Offset(lx, ly), radius: radiusPx));
      }
    }
    return circles;
  }

  /// Renders the masked PNG for [sourceId] at [z]/[x]/[y], or `null` if unknown.
  Future<Uint8List?> renderTile(String sourceId, int z, int x, int y) async {
    final template = _upstreamTemplates[sourceId];
    if (template == null) return null;
    final circles = circlesForTile(z, x, y);
    if (circles.isEmpty) return _emptyTilePng();
    final upstreamBytes = await _fetchUpstreamTile(sourceId, template, z, x, y);
    if (upstreamBytes == null) return _emptyTilePng();
    final rawCircles = [
      for (final rect in circles) (rect.center.dx, rect.center.dy, rect.width / 2),
    ];
    final masked = await Isolate.run(() => _maskTileInIsolate(upstreamBytes, rawCircles));
    return masked ?? _emptyTilePng();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final segments = request.uri.pathSegments;
      if (segments.length != 5 || segments[0] != 'tile') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      final sourceId = segments[1];
      final z = int.tryParse(segments[2]);
      final x = int.tryParse(segments[3]);
      final yRaw = segments[4].endsWith('.png') ? segments[4].substring(0, segments[4].length - 4) : segments[4];
      final y = int.tryParse(yRaw);
      if (z == null || x == null || y == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final bytes = await renderTile(sourceId, z, x, y);
      if (bytes == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.response.add(bytes);
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<Uint8List?> _fetchUpstreamTile(String sourceId, String template, int z, int x, int y) {
    final cacheKey = '$sourceId|$template|$z/$x/$y';
    final cached = _upstreamCache.remove(cacheKey);
    if (cached != null) {
      _upstreamCache[cacheKey] = cached;
      return Future.value(cached);
    }

    return _inFlight[cacheKey] ??= () async {
      final url = template.replaceAll('{z}', '$z').replaceAll('{x}', '$x').replaceAll('{y}', '$y');
      try {
        final response = await _http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
        if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
        final bytes = response.bodyBytes;
        _upstreamCache[cacheKey] = bytes;
        while (_upstreamCache.length > _maxCachedTiles) {
          _upstreamCache.remove(_upstreamCache.keys.first);
        }
        return bytes;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(cacheKey);
      }
    }();
  }

  Uint8List _emptyTilePng() {
    return _transparentTilePng ??= img.encodePng(
      img.Image(width: tileSize, height: tileSize, numChannels: 4),
      level: 1,
    );
  }

  static Uint8List? _maskTileInIsolate(Uint8List upstreamBytes, List<(double, double, double)> circles) {
    final decoded = img.decodeImage(upstreamBytes);
    if (decoded == null) return null;
    final src = (decoded.width == tileSize && decoded.height == tileSize)
        ? decoded
        : img.copyResize(decoded, width: tileSize, height: tileSize);
    final out = img.Image(width: tileSize, height: tileSize, numChannels: 4);

    for (var y = 0; y < tileSize; y++) {
      for (var x = 0; x < tileSize; x++) {
        var inside = false;
        for (final (cx, cy, r) in circles) {
          final dx = x + 0.5 - cx;
          final dy = y + 0.5 - cy;
          if (dx * dx + dy * dy <= r * r) {
            inside = true;
            break;
          }
        }
        if (inside) {
          final pixel = src.getPixel(x, y);
          out.setPixelRgba(x, y, pixel.r, pixel.g, pixel.b, pixel.a);
        }
      }
    }
    return img.encodePng(out, level: 1);
  }

  static double _worldX(double longitude) => (longitude + 180) / 360;

  static double _worldY(double latitude) {
    final sine = math.sin(latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180);
    return 0.5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi);
  }

  static bool _sameCenters(List<LatLng> a, List<LatLng> b, {required num worldSize}) {
    if (a.length != b.length) return false;
    const toleranceDp = 4;
    for (var i = 0; i < a.length; i++) {
      final dx = _worldX(a[i].longitude) - _worldX(b[i].longitude);
      final dy = _worldY(a[i].latitude) - _worldY(b[i].latitude);
      if ((dx - dx.round()).abs() * worldSize > toleranceDp || dy.abs() * worldSize > toleranceDp) return false;
    }
    return true;
  }
}
