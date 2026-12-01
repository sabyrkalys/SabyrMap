import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'crosshair_menu.dart';

/// A compact corner card that keeps the crosshair and on-screen target clear.
Rect longPressMenuBounds(Size size, EdgeInsets padding, Offset press, {Offset? target}) {
  const margin = 8.0;
  const clearance = 24.0;
  final left = padding.left + margin;
  final right = math.max(left, size.width - padding.right - margin);
  final top = padding.top + margin;
  final bottom = math.max(top, size.height - padding.bottom - margin);
  final availableWidth = right - left;
  final availableHeight = bottom - top;
  final widths = [
    math.min(240.0, availableWidth),
    math.min(240.0, math.max(0.0, (availableWidth - clearance * 2) / 2)),
  ];
  final heights = [
    math.min(250.0, availableHeight),
    math.min(250.0, math.max(0.0, (availableHeight - clearance * 2) / 2)),
  ];
  final center = size.center(Offset.zero);
  final candidates = <Rect>[];
  for (final width in widths) {
    for (final height in heights) {
      candidates.addAll([
        Rect.fromLTWH(left, top, width, height),
        Rect.fromLTWH(right - width, top, width, height),
        Rect.fromLTWH(left, bottom - height, width, height),
        Rect.fromLTWH(right - width, bottom - height, width, height),
      ]);
    }
  }
  final safe = candidates
      .where(
        (rect) =>
            !rect.inflate(clearance).contains(center) &&
            !rect.inflate(clearance).contains(press) &&
            (target == null || !rect.inflate(clearance).contains(target)),
      )
      .toList();
  final choices = safe.isEmpty ? candidates : safe;
  choices.sort((a, b) {
    final sizeComparison = (b.width * b.height).compareTo(a.width * a.height);
    return sizeComparison != 0
        ? sizeComparison
        : (a.center - press).distanceSquared.compareTo((b.center - press).distanceSquared);
  });
  return choices.first;
}

/// Places the target's action card near its screen position.
class TargetMenuPositioner extends StatelessWidget {
  const TargetMenuPositioner({super.key, this.target, required this.builder, this.gap = 10});

  final Offset? target;
  final double gap;
  final Widget Function(BuildContext context, double triangleAlignment, bool triangleOnTop) builder;

  static const double _minimumUsefulHeight = 112;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final center = size.center(Offset.zero);
        final target = this.target ?? center;
        final padding = MediaQuery.paddingOf(context);
        final margin = size.shortestSide * .025;
        final leftLimit = padding.left + margin;
        final rightLimit = math.max(leftLimit, size.width - padding.right - margin);
        final width = math.min(CrosshairMenu.preferredWidth(context, size), rightLimit - leftLimit);
        final left = (target.dx - width / 2).clamp(leftLimit, rightLimit - width).toDouble();
        final topLimit = padding.top + 8;
        final bottomLimit = math.max(topLimit, size.height - padding.bottom - 8);
        final overlapsCrosshairX = center.dx >= left && center.dx <= left + width;
        const crosshairClearance = 24.0;
        final aboveTop = overlapsCrosshairX && target.dy > center.dy
            ? math.max(topLimit, center.dy + crosshairClearance)
            : topLimit;
        final belowBottom = overlapsCrosshairX && target.dy < center.dy
            ? math.min(bottomLimit, center.dy - crosshairClearance)
            : bottomLimit;
        final above = math.max(0.0, target.dy - gap - aboveTop);
        final below = math.max(0.0, belowBottom - target.dy - gap);
        // Keep the card on the target's side of the fixed crosshair.
        final showBelow = above < _minimumUsefulHeight && below > above;
        final top = showBelow ? (target.dy + gap).clamp(topLimit, belowBottom) : aboveTop;
        final bottom = showBelow ? size.height - belowBottom : (size.height - target.dy + gap).clamp(0.0, size.height);
        final triangleWidth = CrosshairMenu.triangleWidthOf(context);
        final halfTriangle = triangleWidth / 2;
        final travel = math.max(0.0, width - triangleWidth);
        final triangleCenter = (target.dx - left).clamp(halfTriangle, math.max(halfTriangle, width - halfTriangle));
        final alignment = travel == 0 ? 0.0 : ((triangleCenter - halfTriangle) / travel * 2 - 1).clamp(-1.0, 1.0);
        return Stack(
          children: [
            Positioned(
              left: left,
              width: width,
              top: top,
              bottom: bottom,
              child: Align(
                alignment: showBelow ? Alignment.topCenter : Alignment.bottomCenter,
                child: builder(context, alignment, showBelow),
              ),
            ),
          ],
        );
      },
    );
  }
}
