import 'package:flutter/material.dart';

import '../../app_icons.dart';
import '../../widgets/app_icon.dart';
import 'map_tool.dart';

class MapToolIcon extends StatelessWidget {
  const MapToolIcon({super.key, required this.tool, required this.color});

  final MapTool tool;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 24,
    child: switch (tool) {
      MapTool.mapSearch => AppIcon(AppIcons.search, size: 24, color: color),
      MapTool.nameSearch => Icon(Icons.abc_sharp, size: 24, color: color),
      MapTool.info => AppIcon(AppIcons.info, size: 24, color: color),
      MapTool.openWith => AppIcon(AppIcons.export, size: 24, color: color),
      MapTool.share => Icon(Icons.share_sharp, size: 24, color: color),
      MapTool.copy => Icon(Icons.content_paste_sharp, size: 24, color: color),
      MapTool.autoRouting => Icon(Icons.directions_sharp, size: 24, color: color),
      MapTool.fastRouting => Stack(
        children: [
          Positioned(right: 0, bottom: 0, child: Icon(Icons.directions_sharp, size: 21, color: color)),
          Positioned(left: 0, top: 0, child: Icon(Icons.short_text_sharp, size: 12, color: color)),
        ],
      ),
      _ => CustomPaint(painter: _ToolPainter(tool, color)),
    },
  );
}

/// Simple vector symbols, drawn locally rather than taken from the reference app.
class _ToolPainter extends CustomPainter {
  const _ToolPainter(this.tool, this.color);

  final MapTool tool;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final fill = Paint()..color = color;
    switch (tool) {
      case MapTool.measure:
      case MapTool.projectLocation:
        canvas.drawCircle(const Offset(12, 6), 2.2, stroke);
        canvas.drawLine(const Offset(12, 1), const Offset(12, 3.8), stroke);
        canvas.drawPath(
          Path()
            ..moveTo(10, 8)
            ..lineTo(3, 22)
            ..lineTo(7, 19)
            ..lineTo(12, 9),
          fill,
        );
        canvas.drawPath(
          Path()
            ..moveTo(14, 8)
            ..lineTo(21, 22)
            ..lineTo(17, 19)
            ..lineTo(12, 9),
          fill,
        );
        if (tool == MapTool.projectLocation) {
          canvas.drawLine(const Offset(3, 10), const Offset(1, 13), stroke);
          canvas.drawLine(const Offset(21, 10), const Offset(23, 13), stroke);
          canvas.drawPath(
            Path()
              ..moveTo(9, 17)
              ..lineTo(12, 20)
              ..lineTo(15, 17),
            stroke,
          );
        }
      case MapTool.slope:
        canvas.drawRect(const Rect.fromLTWH(1, 3, 4, 18), fill);
        final tick = Paint()
          ..color = Colors.white
          ..strokeWidth = 1;
        for (var y = 5.0; y < 21; y += 3) {
          canvas.drawLine(Offset(1, y), Offset(3, y), tick);
        }
        canvas.drawLine(const Offset(10, 18), const Offset(21, 7), stroke..strokeWidth = 2.5);
        canvas.drawOval(const Rect.fromLTWH(7, 16, 6, 4), fill);
        canvas.drawOval(const Rect.fromLTWH(18, 5, 6, 4), fill);
      case MapTool.proximityAlert:
        canvas.drawOval(const Rect.fromLTWH(1, 15, 8, 5), fill);
        final wave = Paint()
          ..color = color.withValues(alpha: .25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4;
        canvas.drawPath(
          Path()
            ..moveTo(6, 12)
            ..quadraticBezierTo(18, 14, 11, 22),
          wave,
        );
        canvas.drawPath(
          Path()
            ..moveTo(7, 7)
            ..quadraticBezierTo(27, 11, 16, 24),
          wave,
        );
        canvas.drawPath(
          Path()
            ..moveTo(9, 2)
            ..quadraticBezierTo(35, 9, 21, 24),
          wave,
        );
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_ToolPainter oldDelegate) => oldDelegate.tool != tool || oldDelegate.color != color;
}
