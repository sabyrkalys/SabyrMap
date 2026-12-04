import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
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
  static const double minRadiusPx = 32.0;

  final http.Client _http;
  final double screenRadiusDp;
  final int _maxCachedTiles;

  HttpServer? _server;
  Future<void>? _starting;
  final Map<String, String> _upstreamTemplates = {};
  final LinkedHashMap<String, Uint8List> _upstreamCache = LinkedHashMap();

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
    final quantizedZoom = cameraZoom.roundToDouble();
    final moveThresholdDeg = 0.02 * math.pow(2.0, (10.0 - quantizedZoom).clamp(0.0, 10.0));
    if (_sameCenters(_centers, centers, toleranceDeg: moveThresholdDeg) &&
        (_cameraZoom - quantizedZoom).abs() < 1.5) {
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
      final metersPerPixelAtCamera = 156543.03392 * cosLat / math.pow(2.0, _cameraZoom);
      final metersPerPixelAtTile = 156543.03392 * cosLat / (1 << z);
      final radiusMeters = math.min(maxRadiusMeters, screenRadiusDp * metersPerPixelAtCamera);
      final radiusPx = (radiusMeters / metersPerPixelAtTile).clamp(minRadiusPx, 512.0);
      final gx = ((center.longitude + 180.0) / 360.0) * worldSize;
      final sinLat = math.sin(center.latitude * math.pi / 180.0).clamp(-0.9999, 0.9999);
      final gy = (0.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * worldSize;
      final lx = gx - x * tileSize;
      final ly = gy - y * tileSize;
      if (lx >= -radiusPx && lx <= tileSize + radiusPx && ly >= -radiusPx && ly <= tileSize + radiusPx) {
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
    return _maskTilePng(upstreamBytes, circles);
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
      final template = _upstreamTemplates[sourceId];
      if (z == null || x == null || y == null || template == null) {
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

  Future<Uint8List?> _fetchUpstreamTile(String sourceId, String template, int z, int x, int y) async {
    final cacheKey = '$sourceId|$template|$z/$x/$y';
    final cached = _upstreamCache.remove(cacheKey);
    if (cached != null) {
      _upstreamCache[cacheKey] = cached;
      return cached;
    }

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
    }
  }

  Future<Uint8List> _emptyTilePng() async {
    final cached = _transparentTilePng;
    if (cached != null) return cached;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder, Rect.fromLTWH(0, 0, tileSize.toDouble(), tileSize.toDouble()));
    final image = await recorder.endRecording().toImage(tileSize, tileSize);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final bytes = data!.buffer.asUint8List();
    _transparentTilePng = bytes;
    return bytes;
  }

  Future<Uint8List> _maskTilePng(Uint8List upstreamBytes, List<Rect> circles) async {
    final codec = await ui.instantiateImageCodec(upstreamBytes);
    final frame = await codec.getNextFrame();
    final srcImage = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Rect.fromLTWH(0, 0, tileSize.toDouble(), tileSize.toDouble()));
    final clipPath = ui.Path();
    for (final rect in circles) {
      clipPath.addOval(rect);
    }
    canvas.clipPath(clipPath);
    canvas.drawImageRect(
      srcImage,
      Rect.fromLTWH(0, 0, srcImage.width.toDouble(), srcImage.height.toDouble()),
      Rect.fromLTWH(0, 0, tileSize.toDouble(), tileSize.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    srcImage.dispose();
    final masked = await recorder.endRecording().toImage(tileSize, tileSize);
    final data = await masked.toByteData(format: ui.ImageByteFormat.png);
    masked.dispose();
    return data!.buffer.asUint8List();
  }

  static bool _sameCenters(List<LatLng> a, List<LatLng> b, {double toleranceDeg = 1e-5}) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i].latitude - b[i].latitude).abs() > toleranceDeg ||
          (a[i].longitude - b[i].longitude).abs() > toleranceDeg) {
        return false;
      }
    }
    return true;
  }
}
