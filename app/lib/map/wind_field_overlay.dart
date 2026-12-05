import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'services/wind_field_service.dart';

/// The screen mapping the streaks are drawn with.
///
/// MapLibre reports the camera, so this mirrors its own projection: a 512 px
/// world at zoom 0, Mercator in Y, bearing rotating the map on screen. Tilt is
/// not applied — at high pitch a streak lands a few pixels off, which is
/// cheaper than asking the platform for a projection per particle per frame.
class WindFlowProjection {
  WindFlowProjection({
    required this.centerLatitude,
    required this.centerLongitude,
    required this.zoom,
    required this.bearing,
    required this.size,
  });

  final double centerLatitude;
  final double centerLongitude;
  final double zoom;
  final double bearing;
  final Size size;

  static const double _tileSize = 512;

  double get _worldSize => _tileSize * math.pow(2.0, zoom);

  Offset project(double latitude, double longitude) {
    final world = _worldSize;
    final dx = (_worldX(longitude) - _worldX(centerLongitude)) * world;
    final dy = (_worldY(latitude) - _worldY(centerLatitude)) * world;
    final radians = bearing * math.pi / 180;
    final cosB = math.cos(radians);
    final sinB = math.sin(radians);
    return Offset(
      dx * cosB + dy * sinB + size.width / 2,
      -dx * sinB + dy * cosB + size.height / 2,
    );
  }

  bool isOnScreen(Offset point, {double margin = 24}) =>
      point.dx >= -margin &&
      point.dy >= -margin &&
      point.dx <= size.width + margin &&
      point.dy <= size.height + margin;

  /// Metres per screen pixel at [latitude].
  double metersPerPixel(double latitude) {
    final cosLat = math.cos(latitude * math.pi / 180).abs().clamp(0.01, 1.0);
    return 156543.03392 * cosLat / math.pow(2.0, zoom);
  }

  static double metersPerDegree(double latitude) =>
      111320.0 * math.cos(latitude * math.pi / 180).abs().clamp(0.05, 1.0);

  static double _worldX(double longitude) => (longitude + 180) / 360;

  static double _worldY(double latitude) {
    final sine = math.sin(latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180);
    return 0.5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi);
  }
}

/// One drifting trail: the last few screen positions of a single particle.
class WindStreak {
  const WindStreak(this.points);

  final List<Offset> points;

  Offset get head => points.last;
}

class _WindParticle {
  _WindParticle({required this.latitude, required this.longitude});

  double latitude;
  double longitude;
  double ageSeconds = 0;
  final List<Offset> trail = [];
}

/// Advects particles through a [WindField] and keeps their screen trails.
///
/// Particles live in geographic coordinates and are projected only when a trail
/// point is recorded, so panning and zooming don't drag the weather along: the
/// projection changes, the field doesn't.
class WindParticleSystem {
  WindParticleSystem({
    required this.field,
    int? count,
    math.Random? random,
    this.pace = 90,
    this.maxTrail = 6,
    this.maxAgeSeconds = 2.2,
  }) : _random = random ?? math.Random(7) {
    for (var i = 0; i < (count ?? 180); i++) {
      _particles.add(_spawn());
    }
  }

  final WindField field;
  final math.Random _random;

  /// How much faster than real wind the streaks drift. Real 5 m/s moves a
  /// particle a couple of pixels per second at map zooms — invisible.
  final double pace;
  final int maxTrail;
  final double maxAgeSeconds;

  final List<_WindParticle> _particles = [];

  int get length => _particles.length;

  List<WindStreak> get streaks => [
        for (final particle in _particles)
          if (particle.trail.length >= 2) WindStreak(List.unmodifiable(particle.trail)),
      ];

  void step({required Duration delta, required WindFlowProjection projection}) {
    final seconds = delta.inMicroseconds / Duration.microsecondsPerSecond;
    if (!seconds.isFinite || seconds <= 0) return;
    final dt = math.min(seconds, 0.1);
    for (final particle in _particles) {
      final vector = field.vectorAt(particle.latitude, particle.longitude);
      if (vector != null && vector.speedMs > 0.01) {
        final meters = vector.speedMs * pace * dt;
        final radians = vector.towardDegrees * math.pi / 180;
        final metersPerDegree = WindFlowProjection.metersPerDegree(particle.latitude);
        particle.latitude += math.cos(radians) * meters / metersPerDegree;
        particle.longitude += math.sin(radians) * meters / metersPerDegree;
      }
      particle.ageSeconds += seconds;
      final point = projection.project(particle.latitude, particle.longitude);
      particle.trail.add(point);
      while (particle.trail.length > maxTrail) {
        particle.trail.removeAt(0);
      }
      if (particle.ageSeconds >= maxAgeSeconds ||
          !projection.isOnScreen(point) ||
          !field.contains(particle.latitude, particle.longitude)) {
        final fresh = _spawn();
        particle
          ..latitude = fresh.latitude
          ..longitude = fresh.longitude
          ..ageSeconds = 0
          ..trail.clear();
      }
    }
  }

  _WindParticle _spawn() => _WindParticle(
        latitude: field.south + (field.north - field.south) * _random.nextDouble(),
        longitude: field.west + (field.east - field.west) * _random.nextDouble(),
      );
}

/// Draws moving wind streaks over the whole map, the way a weather layer reads
/// in a consumer map app: direction comes from the sampled field, motion from
/// the particle system, and nothing is painted where the field has no wind.
///
/// The camera arrives as a listenable, not as constructor values: the map moves
/// every frame while panning, and rebuilding this subtree on each of those
/// frames would rebuild everything the HUD stacks on top of it.
class WindFieldOverlay extends StatefulWidget {
  const WindFieldOverlay({
    super.key,
    required this.field,
    required this.camera,
    required this.color,
    this.opacity = 1,
    this.pace = 90,
    this.reducedMotion = false,
  });

  final WindField? field;
  final ValueListenable<CameraPosition?> camera;
  final Color color;
  final double opacity;
  final double pace;
  final bool reducedMotion;

  @override
  State<WindFieldOverlay> createState() => _WindFieldOverlayState();
}

class _WindFieldOverlayState extends State<WindFieldOverlay> with TickerProviderStateMixin {
  final ValueNotifier<int> _repaint = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _previous = Duration.zero;
  WindParticleSystem? _system;
  WindField? _systemField;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.camera.addListener(_onCameraChanged);
    _syncTicker();
  }

  @override
  void didUpdateWidget(WindFieldOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.camera, widget.camera)) {
      oldWidget.camera.removeListener(_onCameraChanged);
      widget.camera.addListener(_onCameraChanged);
    }
    if (!identical(oldWidget.field, widget.field)) {
      _previous = Duration.zero;
      _drawStillFrameIfNeeded();
    }
    _syncTicker();
  }

  /// One ticker for the widget's whole life. Creating a new one after
  /// disposing the previous throws under `SingleTickerProviderStateMixin`,
  /// which is exactly what a rebuild with a different field used to do.
  void _syncTicker() {
    final shouldRun = widget.field != null && !widget.reducedMotion;
    if (shouldRun) {
      if (!_ticker.isActive) {
        _previous = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
      _previous = Duration.zero;
    }
  }

  void _onCameraChanged() {
    if (!_ticker.isActive) _drawStillFrameIfNeeded();
  }

  WindFlowProjection? _projection() {
    final camera = widget.camera.value;
    if (camera == null || _size.isEmpty) return null;
    return WindFlowProjection(
      centerLatitude: camera.target.latitude,
      centerLongitude: camera.target.longitude,
      zoom: camera.zoom,
      bearing: camera.bearing,
      size: _size,
    );
  }

  WindParticleSystem _systemFor(WindField field) {
    final existing = _system;
    if (existing != null && identical(_systemField, field)) return existing;
    final created = WindParticleSystem(field: field, pace: widget.pace);
    _system = created;
    _systemField = field;
    return created;
  }

  /// A still frame of the same streaks: direction stays readable for anyone who
  /// turned animations off.
  void _drawStillFrameIfNeeded() {
    final field = widget.field;
    if (field == null || field.isEmpty) return;
    final projection = _projection();
    if (projection == null) return;
    _systemFor(field).step(delta: const Duration(milliseconds: 320), projection: projection);
    _repaint.value++;
  }

  void _onTick(Duration elapsed) {
    final field = widget.field;
    final projection = _projection();
    if (field == null || projection == null) {
      _previous = elapsed;
      return;
    }
    final delta = _previous == Duration.zero ? const Duration(milliseconds: 16) : elapsed - _previous;
    _previous = elapsed;
    _systemFor(field).step(delta: delta, projection: projection);
    _repaint.value++;
  }

  @override
  void dispose() {
    widget.camera.removeListener(_onCameraChanged);
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    if (field == null || field.isEmpty || widget.opacity <= 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        _size = size;
        final system = _systemFor(field);
        if (!_ticker.isActive) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _drawStillFrameIfNeeded();
          });
        }
        return IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: size,
              painter: _WindPainter(
                system: system,
                color: widget.color,
                opacity: widget.opacity,
                repaint: _repaint,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WindPainter extends CustomPainter {
  _WindPainter({required this.system, required this.color, required this.opacity, super.repaint});

  final WindParticleSystem system;
  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = opacity.clamp(0.0, 1.0);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    for (final streak in system.streaks) {
      final points = streak.points;
      for (var i = 1; i < points.length; i++) {
        final tail = i / points.length;
        paint
          ..strokeWidth = 0.9 + 1.1 * tail
          ..color = color.withAlpha((210 * (0.1 + 0.8 * tail) * fade).round());
        canvas.drawLine(points[i - 1], points[i], paint);
      }
      paint.color = color.withAlpha((220 * fade).round());
      canvas.drawCircle(points.last, 1.1, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
    }
  }

  @override
  bool shouldRepaint(_WindPainter oldDelegate) =>
      oldDelegate.system != system || oldDelegate.color != color || oldDelegate.opacity != opacity;
}
