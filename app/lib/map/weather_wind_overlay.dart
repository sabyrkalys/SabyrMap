import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'services/open_meteo_service.dart';

/// A wind reading applies to its own local zone, not to the whole viewport.
class WeatherWindOverlay extends StatefulWidget {
  const WeatherWindOverlay({
    super.key,
    required this.centers,
    required this.camera,
    required this.project,
    required this.fetch,
    required this.opacity,
    required this.paused,
    required this.radius,
  });

  final List<LatLng> centers;
  final CameraPosition camera;
  final Future<List<Offset>> Function(List<LatLng>) project;
  final Future<WeatherInfo?> Function(double, double) fetch;
  final double opacity;
  final bool paused;
  final double radius;

  @override
  State<WeatherWindOverlay> createState() => _WeatherWindOverlayState();
}

class _WeatherWindOverlayState extends State<WeatherWindOverlay> with SingleTickerProviderStateMixin {
  static const _refreshInterval = Duration(minutes: 5);
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 120));
  final _cache = <(int, int), (DateTime, Future<WeatherInfo?>)>{};
  Timer? _debounce;
  Timer? _refresh;
  Size _size = Size.zero;
  int _generation = 0;
  List<_WindZone> _zones = const [];
  String? _readout;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(_refreshInterval, (_) => _schedule());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClock();
  }

  @override
  void didUpdateWidget(WeatherWindOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.camera != widget.camera ||
        oldWidget.paused != widget.paused ||
        oldWidget.radius != widget.radius ||
        !_samePoints(oldWidget.centers, widget.centers)) {
      _schedule();
    }
  }

  static bool _samePoints(List<LatLng> a, List<LatLng> b) =>
      a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

  void _syncClock() {
    final animate = !widget.paused &&
        !MediaQuery.disableAnimationsOf(context) &&
        _zones.any((zone) => zone.speed >= 0.2);
    if (animate && !_clock.isAnimating) _clock.repeat();
    if (!animate && _clock.isAnimating) _clock.stop();
  }

  void _schedule() {
    final generation = ++_generation;
    _debounce?.cancel();
    _zones = const [];
    _readout = null;
    _syncClock();
    if (!widget.paused && !_size.isEmpty) {
      _debounce = Timer(const Duration(milliseconds: 300), () => unawaited(_load(generation)));
    }
  }

  Future<WeatherInfo?> _sample(LatLng point) {
    final key = ((point.latitude * 50).round(), (point.longitude * 50).round());
    final now = DateTime.now();
    final cached = _cache[key];
    if (cached != null && now.difference(cached.$1) < _refreshInterval) return cached.$2;
    if (_cache.length >= 64 && !_cache.containsKey(key)) _cache.remove(_cache.keys.first);
    final pending = widget.fetch(key.$1 / 50, key.$2 / 50);
    _cache[key] = (now, pending);
    return pending;
  }

  Future<void> _load(int generation) async {
    bool current() => mounted && _generation == generation;
    try {
      final centers = widget.centers;
      if (centers.isEmpty) return;
      final screen = await widget.project(centers);
      if (!current()) return;
      final bounds = (Offset.zero & _size).inflate(widget.radius);
      final selected = <int>[];
      for (var i = 0; i < screen.length && selected.length < 5; i++) {
        if (!bounds.contains(screen[i])) continue;
        if (selected.any((j) => (screen[i] - screen[j]).distance < widget.radius)) continue;
        selected.add(i);
      }
      final samples = await Future.wait([for (final i in selected) _sample(centers[i])]);
      if (!current()) return;
      final destinations = <LatLng>[];
      final valid = <(int, double)>[];
      String? readout;
      for (var j = 0; j < selected.length; j++) {
        final i = selected[j];
        final info = samples[j];
        final speed = info?.windSpeedMs;
        final from = info?.windDirectionDeg;
        if (speed == null || !speed.isFinite || speed < 0 || (from == null && speed >= 0.2)) {
          if (i == 0) readout = 'Ветер: нет данных';
          continue;
        }
        if (i == 0) {
          readout = speed < 0.2
              ? 'Ветер: штиль'
              : 'Ветер: ${speed.toStringAsFixed(1).replaceAll('.', ',')} м/с, ${info!.windDirectionLabel}';
        }
        if (speed < 0.2) continue;
        // One short geographic step so the projected vector respects bearing and tilt.
        final degrees = 360 * 24 / (512 * math.pow(2, widget.camera.zoom));
        destinations.add(windDownstreamPoint(centers[i], from!, degrees));
        valid.add((i, speed));
      }
      final projected = destinations.isEmpty ? const <Offset>[] : await widget.project(destinations);
      if (!current()) return;
      final zones = <_WindZone>[];
      for (var j = 0; j < valid.length; j++) {
        final (i, speed) = valid[j];
        final delta = projected[j] - screen[i];
        if (delta.distance.isFinite && delta.distance > 0.1 && delta.distance < 200) {
          zones.add(_WindZone(screen[i], delta / delta.distance, speed));
        }
      }
      setState(() {
        _zones = zones;
        _readout = readout;
      });
      _syncClock();
    } catch (_) {
      if (current()) setState(() => _readout = 'Ветер: нет данных');
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _refresh?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final size = constraints.biggest;
    if (_size != size) {
      _size = size;
      _schedule();
    }
    final colors = Theme.of(context).colorScheme;
    final static = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_zones.isNotEmpty)
            RepaintBoundary(
              child: CustomPaint(
                painter: _WindPainter(_zones, _clock, widget.opacity, widget.radius, static),
              ),
            ),
          if (_readout case final label?)
            Center(
              child: Transform.translate(
                offset: const Offset(0, 38),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: colors.onSurface)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  });
}

/// Wind direction is reported as where it comes from; particles travel away.
@visibleForTesting
LatLng windDownstreamPoint(LatLng origin, int fromDegrees, double longitudeStep) {
  final toward = (fromDegrees + 180) * math.pi / 180;
  final longitude = origin.longitude + math.sin(toward) * longitudeStep;
  final latitude = origin.latitude + math.cos(toward) * longitudeStep * math.cos(origin.latitude * math.pi / 180);
  return LatLng(latitude.clamp(-85.0511, 85.0511), (longitude + 180) % 360 - 180);
}

class _WindZone {
  const _WindZone(this.center, this.flow, this.speed);
  final Offset center;
  final Offset flow;
  final double speed;
}

class _WindPainter extends CustomPainter {
  _WindPainter(this.zones, this.clock, this.opacity, this.radius, this.still) : super(repaint: still ? null : clock);

  final List<_WindZone> zones;
  final Animation<double> clock;
  final double opacity;
  final double radius;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()..strokeWidth = 3.0..strokeCap = StrokeCap.round;
    final ink = Paint()..strokeWidth = 1.4..strokeCap = StrokeCap.round;
    const count = 46;
    for (final zone in zones) {
      final perpendicular = Offset(-zone.flow.dy, zone.flow.dx);
      final length = (5 + zone.speed * 0.45).clamp(5.0, 16.0);
      // Whole cycles per clock period, so restarting the clock cannot jump.
      final cycles = (22 + zone.speed * 6).clamp(24.0, 100.0).round();
      for (var i = 0; i < count; i++) {
        final lateral = (((i * 0.61803398875) % 1) * 2 - 1) * radius;
        final span = math.sqrt(radius * radius - lateral * lateral);
        final phase = (i * 0.754877666 + (still ? 0 : clock.value * cycles)) % 1;
        final head = zone.center + perpendicular * lateral + zone.flow * ((phase * 2 - 1) * span);
        final strength = (1 - lateral.abs() / radius) * (math.sin(phase * math.pi)) * opacity;
        if (strength < 0.03) continue;
        final tail = head - zone.flow * math.min(length, phase * 2 * span);
        edge.color = const Color(0xFF083447).withValues(alpha: strength * 0.85);
        ink.color = const Color(0xFFC4FAFF).withValues(alpha: strength);
        canvas.drawLine(tail, head, edge);
        canvas.drawLine(tail, head, ink);
        canvas.drawCircle(head, 1.05, ink);
      }
    }
  }

  @override
  bool shouldRepaint(_WindPainter oldDelegate) =>
      zones != oldDelegate.zones || opacity != oldDelegate.opacity || radius != oldDelegate.radius || still != oldDelegate.still;
}
