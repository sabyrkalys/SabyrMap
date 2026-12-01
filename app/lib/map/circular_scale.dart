import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/settings_model.dart';
import 'geo_utils.dart';
import 'map_scale.dart';

/// A screen-centred scale; the map's bearing controls the compass markings.
class CircularScale extends StatelessWidget {
  const CircularScale({
    super.key,
    required this.zoom,
    required this.latitude,
    required this.bearing,
    required this.units,
    required this.languageCode,
  });

  final double zoom;
  final double latitude;
  final double bearing;
  final UnitSettings units;
  final String languageCode;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      key: const Key('circular_scale'),
      painter: CircularScalePainter(
        zoom: zoom,
        latitude: latitude,
        bearing: bearing,
        units: units,
        languageCode: languageCode,
      ),
      size: Size.infinite,
    ),
  );
}

/// Spacing in ground metres and logical pixels for the innermost ring.
({double meters, double radius}) circularScaleStep(Size size, double zoom, double latitude, {UnitSettings units = const UnitSettings()}) {
  final bar = scaleBar(zoom, latitude, maxWidthDp: size.shortestSide * .2, units: units);
  return (meters: bar.meters, radius: bar.widthDp);
}

class CircularScalePainter extends CustomPainter {
  const CircularScalePainter({
    required this.zoom,
    required this.latitude,
    required this.bearing,
    required this.units,
    required this.languageCode,
  });

  final double zoom;
  final double latitude;
  final double bearing;
  final UnitSettings units;
  final String languageCode;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = size.center(Offset.zero);
    final step = circularScaleStep(size, zoom, latitude, units: units);
    if (!step.radius.isFinite || step.radius <= 0) return;
    final outline = Paint()
      ..color = const Color(0xCC000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8;
    final line = Paint()
      ..color = const Color(0xF0FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var ring = 1; ring <= 3; ring++) {
      final radius = step.radius * ring;
      canvas.drawCircle(center, radius, outline);
      canvas.drawCircle(center, radius, line);
      final angle = math.pi * .38;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      _text(canvas, formatDistance(step.meters * ring, units, languageCode: languageCode), point, 11);
    }

    final rotation = -bearing * math.pi / 180;
    for (var degree = 0; degree < 360; degree += 5) {
      if (degree % 10 != 0 && degree % 45 != 0) continue;
      final angle = (degree - 90) * math.pi / 180 + rotation;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final tick = degree % 30 == 0 ? 9.0 : 5.0;
      final a = center + direction * (step.radius - tick);
      final b = center + direction * (step.radius + 1);
      canvas.drawLine(a, b, outline);
      canvas.drawLine(a, b, line);
      if (degree % 45 == 0) {
        final labels = languageCode == 'ru'
            ? const ['С', 'СВ', 'В', 'ЮВ', 'Ю', 'ЮЗ', 'З', 'СЗ']
            : const ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
        _text(canvas, labels[degree ~/ 45], center + direction * (step.radius + 12), 11);
      }
    }
    final north = Offset(math.cos(-math.pi / 2 + rotation), math.sin(-math.pi / 2 + rotation));
    final tangent = Offset(-north.dy, north.dx);
    final tip = center + north * (step.radius + 9);
    final base = center + north * (step.radius - 2);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((base + tangent * 4).dx, (base + tangent * 4).dy)
        ..lineTo((base - tangent * 4).dx, (base - tangent * 4).dy)
        ..close(),
      Paint()..color = const Color(0xFFE32B2B),
    );
  }

  void _text(Canvas canvas, String value, Offset center, double size) {
    final text = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: Colors.white,
          fontSize: size,
          fontWeight: FontWeight.w600,
          shadows: const [
            Shadow(color: Colors.black, blurRadius: 3),
            Shadow(color: Colors.black, blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  @override
  bool shouldRepaint(CircularScalePainter old) =>
      zoom != old.zoom ||
      latitude != old.latitude ||
      bearing != old.bearing ||
      units != old.units ||
      languageCode != old.languageCode;
}
