import '../theme/app_text_scaler.dart';
import '../navigation/measure/wgs84_geodesic.dart';
import '../navigation/measure/measurement_format.dart';
import 'dart:math' as math;

import 'package:app/landmarks/composite/distance/geo_math.dart';
import 'package:app/landmarks/models/landmark_location.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../l10n/app_localizations.dart';
import 'geo_utils.dart';
import 'map_scale.dart';
import '../settings/settings_model.dart';

/// Round «+» / «−» buttons stacked vertically, bottom-right over the map.
class MapZoomButtons extends StatelessWidget {
  const MapZoomButtons({
    super.key,
    required this.onZoomIn,
    required this.onZoomOut,
    this.onHoldIn,
    this.onHoldOut,
    this.scale = 1,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback? onHoldIn;
  final VoidCallback? onHoldOut;
  final double scale;

  static const double _spacing = 12;
  static const double height = 2 * MapRoundButton.defaultSize + _spacing;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MapRoundButton(
          key: const Key('zoom_in_button'),
          onTap: onZoomIn,
          onLongPress: onHoldIn,
          size: MapRoundButton.defaultSize * scale,
          child: Icon(Icons.add, size: 24 * scale, color: MapRoundButton.iconColor),
        ),
        SizedBox(height: _spacing * scale),
        MapRoundButton(
          key: const Key('zoom_out_button'),
          onTap: onZoomOut,
          onLongPress: onHoldOut,
          size: MapRoundButton.defaultSize * scale,
          child: Icon(Icons.remove, size: 24 * scale, color: MapRoundButton.iconColor),
        ),
      ],
    );
  }
}

class MapZoomSlider extends StatefulWidget {
  const MapZoomSlider({super.key, required this.zoom, required this.onMove, required this.onEnd});

  static const double hitSize = 48;

  final double zoom;
  final ValueChanged<double> onMove;
  final ValueChanged<double> onEnd;

  @override
  State<MapZoomSlider> createState() => _MapZoomSliderState();
}

class _MapZoomSliderState extends State<MapZoomSlider> {
  static const double _dragDistancePerZoomLevel = 20;
  double? _startZoom;
  double? _dragZoom;
  double _startY = 0;
  double _travel = 0;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).zoomSlider;
    final zoom = _dragZoom ?? widget.zoom;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(-1),
      },
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: Semantics(
          key: const Key('map_zoom_slider'),
          label: label,
          value: zoom.toStringAsFixed(1),
          increasedValue: (zoom + 1).clamp(0.0, mapMaxZoom).toStringAsFixed(1),
          decreasedValue: (zoom - 1).clamp(0.0, mapMaxZoom).toStringAsFixed(1),
          slider: true,
          onIncrease: widget.zoom < mapMaxZoom ? () => _step(1) : null,
          onDecrease: widget.zoom > 0 ? () => _step(-1) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onVerticalDragStart: _start,
            onVerticalDragUpdate: _move,
            onVerticalDragEnd: (_) => _finish(),
            onVerticalDragCancel: _finish,
            child: SizedBox.square(
              dimension: MapZoomSlider.hitSize,
              child: AnimatedSlide(
                offset: Offset(0, (_travel / MapZoomSlider.hitSize).clamp(-1.0, 1.0)),
                duration: _startZoom == null ? const Duration(milliseconds: 140) : Duration.zero,
                curve: Curves.easeOut,
                child: Center(
                  child: Material(
                    color: colors.primary,
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                      side: _focused ? BorderSide(color: colors.onPrimary) : BorderSide.none,
                    ),
                    child: SizedBox(
                      width: 34,
                      height: 16,
                      child: Center(child: Container(width: 14, height: 2, color: colors.onPrimary)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _start(DragStartDetails details) {
    _startZoom = widget.zoom;
    _startY = details.globalPosition.dy;
  }

  void _move(DragUpdateDetails details) {
    final startZoom = _startZoom!;
    final travel = details.globalPosition.dy - _startY;
    final zoom = (startZoom - travel / _dragDistancePerZoomLevel).clamp(0.0, mapMaxZoom);
    if (zoom != (_dragZoom ?? startZoom)) widget.onMove(zoom);
    setState(() {
      _travel = travel;
      _dragZoom = zoom;
    });
  }

  void _finish() {
    if (_startZoom == null) return;
    final zoom = _dragZoom;
    setState(() {
      _startZoom = null;
      _dragZoom = null;
      _travel = 0;
    });
    if (zoom != null) widget.onEnd(zoom);
  }

  void _step(int direction) {
    final zoom = (widget.zoom + direction).clamp(0.0, mapMaxZoom);
    if (zoom == widget.zoom) return;
    widget.onMove(zoom);
    widget.onEnd(zoom);
  }
}

/// Round button over the map (zoom, orthophotos): 48 dp, shadow. White;
/// with [active] (a switch that is on) — filled teal, for a white icon.
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({
    super.key,
    required this.child,
    required this.onTap,
    this.tooltip,
    this.active = false,
    this.onLongPress,
    this.size = defaultSize,
  });

  static const double defaultSize = 48;
  static const Color iconColor = Color(0xFF16181A);
  static const Color activeColor = Color(0xFF00897B);

  /// Icon colour for [active].
  static Color iconColorFor(bool active) => active ? Colors.white : iconColor;

  final Widget child;
  final VoidCallback onTap;
  final String? tooltip;
  final VoidCallback? onLongPress;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? activeColor : Colors.white,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black54,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Tooltip(
          message: tooltip ?? '',
          triggerMode: tooltip == null ? TooltipTriggerMode.manual : TooltipTriggerMode.longPress,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Plate with the distance from the crosshair to the target, «36,64 км»;
/// the map screen puts it right of the crosshair.
class TargetDistanceLabel extends StatelessWidget {
  const TargetDistanceLabel({
    super.key,
    required this.from,
    required this.to,
    this.units = const UnitSettings(),
    this.earthRadiusMeters = 6371000,
    this.color,
    this.languageCode = 'ru',
    this.fontSize = 14,
  });

  final LatLng from;
  final LatLng to;
  final UnitSettings units;
  final double earthRadiusMeters;
  final Color? color;
  final String languageCode;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final meters = distanceMeters(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
      earthRadiusMeters: earthRadiusMeters,
    );
    final background = color ?? Color(const TargetLineSettings().colorArgb);
    final translucent = background.a < 0.75;
    final darkText = !translucent && ThemeData.estimateBrightnessForColor(background) == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25 * background.a), blurRadius: 4, offset: const Offset(0, 1)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          formatDistance(meters, units, languageCode: languageCode),
          style: TextStyle(
            color: darkText ? Colors.black87 : Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            shadows: translucent ? const [Shadow(color: Colors.black87, blurRadius: 3)] : null,
          ),
        ),
      ),
    );
  }
}

/// Positions the Flutter label relative to the target projected by the native map.
class ProjectedTargetLabel extends StatelessWidget {
  const ProjectedTargetLabel({
    super.key,
    required this.point,
    required this.position,
    required this.offset,
    required this.dotRadius,
    required this.child,
  });

  final Offset point;
  final LabelPosition position;
  final double offset;
  final double dotRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomSingleChildLayout(delegate: _TargetLabelLayout(point, position, offset + dotRadius), child: child),
  );
}

class _TargetLabelLayout extends SingleChildLayoutDelegate {
  _TargetLabelLayout(this.point, this.position, this.gap);
  final Offset point;
  final LabelPosition position;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(constraints.biggest);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var x = switch (position) {
      LabelPosition.right => point.dx + gap,
      LabelPosition.left => point.dx - gap - childSize.width,
      LabelPosition.top => point.dx - childSize.width / 2,
    };
    final y = switch (position) {
      LabelPosition.top => point.dy - gap - childSize.height,
      _ => point.dy - childSize.height / 2,
    };
    if (position == LabelPosition.right && x + childSize.width > size.width) x = point.dx - gap - childSize.width;
    if (position == LabelPosition.left && x < 0) x = point.dx + gap;
    return Offset(
      x.clamp(0.0, math.max(0.0, size.width - childSize.width)),
      y.clamp(0.0, math.max(0.0, size.height - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_TargetLabelLayout old) => old.point != point || old.position != position || old.gap != gap;
}

/// Расстояние и азимут от последней точки рисуемого маршрута до прицела:
/// «285 м» над «150.1°», в белой обводке — без плашки, чтобы
/// не закрывать карту.
class DrawingLegLabel extends StatelessWidget {
  const DrawingLegLabel({
    super.key,
    required this.from,
    required this.to,
    this.units = const UnitSettings(),
    this.languageCode = 'ru',
    this.coordinateSystem = 'wgs84',
    this.hideZero = false,
    this.measurement = false,
  });

  final LandmarkLocation from;
  final String coordinateSystem;
  final LatLng to;
  final bool hideZero;
  final bool measurement;
  final UnitSettings units;
  final String languageCode;

  static const TextStyle _style = TextStyle(
    color: Color(0xFFE0218A),
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.15,
    shadows: [
      Shadow(color: Colors.white, blurRadius: 2),
      Shadow(color: Colors.white, blurRadius: 4),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final inverse = measurement
        ? Wgs84Geodesic.inverse(from.latitude, from.longitude, to.latitude, to.longitude)
        : null;
    final meters =
        inverse?.distanceMeters ??
        distanceMeters(
          from.latitude,
          from.longitude,
          to.latitude,
          to.longitude,
          earthRadiusMeters: GeoMath.earthRadiusMeters,
        );
    if (hideZero && meters < .001) return const SizedBox.shrink();
    final azimuth = inverse?.azimuthDegrees ?? bearingDegrees(from.latitude, from.longitude, to.latitude, to.longitude);
    return Text(
      '${measurement ? formatMeasurementDistance(meters, units, languageCode: languageCode) : formatDistance(meters, units, languageCode: languageCode)}\n${formatBearing(bearingFromNorth(azimuth, from.latitude, from.longitude, units.northReference, coordinateSystem: coordinateSystem), units, languageCode: languageCode)}',
      textAlign: TextAlign.center,
      style: measurement ? _style.copyWith(fontSize: 16 / AppTextScaler.factor) : _style,
    );
  }
}
