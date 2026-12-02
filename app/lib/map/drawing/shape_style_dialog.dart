import 'package:flutter/material.dart';

import '../../landmarks/models/shape_style.dart';
import '../../theme/app_text_scaler.dart';
import '../../waypoints/waypoint_dialog/waypoint_property.dart';

Future<WaypointPropertyType?> showShapeMoreProperties(BuildContext context, List<WaypointProperty> properties) =>
    showDialog<WaypointPropertyType>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).shortestSide * .85625),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        child: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 18, 24, 8),
                child: Text(
                  'Ещё…',
                  style: TextStyle(fontSize: 20 / AppTextScaler.factor, color: Color(0xFF212121)),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final property in properties)
                        ListTile(
                          key: Key('shape_property_${property.type.name}'),
                          minTileHeight: 48,
                          leading: Icon(property.icon, size: 20, color: const Color(0xFF212121)),
                          title: Text(
                            property.title,
                            style: const TextStyle(fontSize: 18 / AppTextScaler.factor, fontWeight: FontWeight.w400),
                          ),
                          onTap: () => Navigator.pop(context, property.type),
                        ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF009E91),
                      minimumSize: const Size(64, 54),
                    ),
                    child: const Text('ОТМЕНА', style: TextStyle(fontSize: 14 / AppTextScaler.factor)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

Future<ShapeStyle?> showShapeStyleDialog(
  BuildContext context,
  ShapeStyle current, {
  required Color color,
  bool text = false,
}) {
  final width = MediaQuery.sizeOf(context).shortestSide * .85625;
  const ink = Color(0xFF212121);
  const accent = Color(0xFF009E91);
  const rowStyle = TextStyle(fontSize: 18 / AppTextScaler.factor, color: ink, letterSpacing: 0);
  return showDialog<ShapeStyle>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      constraints: BoxConstraints(maxWidth: width),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 18, 24, 8),
              child: Text(
                'Стиль',
                style: TextStyle(fontSize: 20 / AppTextScaler.factor, color: ink, letterSpacing: 0),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: text
                      ? [
                          for (final placement in TextPlacement.values)
                            InkWell(
                              key: Key('shape_text_style_${placement.name}'),
                              onTap: () => Navigator.pop(context, current.copyWith(placement: placement)),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  child: Row(
                                    children: [
                                      Icon(
                                        switch (placement) {
                                          TextPlacement.centered => Icons.unfold_more_sharp,
                                          TextPlacement.right => Icons.arrow_forward_sharp,
                                          TextPlacement.left => Icons.arrow_back_sharp,
                                          _ => Icons.circle,
                                        },
                                        size: 18,
                                        color: ink,
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Text(
                                          textPlacementLabel(placement),
                                          style: rowStyle.copyWith(
                                            fontWeight: placement == current.placement
                                                ? FontWeight.w700
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ]
                      : [
                          for (final fill in ShapeFill.values)
                            InkWell(
                              key: Key('shape_fill_${fill.name}'),
                              onTap: () => Navigator.pop(context, current.copyWith(fill: fill)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                child: Semantics(
                                  label: fill == ShapeFill.outlined
                                      ? 'Контур и полупрозрачная заливка'
                                      : 'Сплошная заливка',
                                  selected: current.fill == fill,
                                  child: Container(
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: fill == ShapeFill.solid ? 1 : .2),
                                      border: fill == ShapeFill.outlined ? Border.all(color: color, width: 3) : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(foregroundColor: accent, minimumSize: const Size(64, 54)),
                  child: const Text('ОТМЕНА', style: TextStyle(fontSize: 14 / AppTextScaler.factor)),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String textPlacementLabel(TextPlacement placement) => switch (placement) {
  TextPlacement.defaults => 'Местоположение, Имя (по умолчанию)',
  TextPlacement.location => 'Местоположение',
  TextPlacement.locationName => 'Местоположение, Имя',
  _ => 'Имя',
};
