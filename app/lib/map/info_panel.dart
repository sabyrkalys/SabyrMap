import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../app_icons.dart';
import '../l10n/app_localizations.dart';
import '../menu/menu_toggles.dart';
import '../settings/settings_model.dart';
import '../widgets/app_icon.dart';
import 'geo_utils.dart';
import 'tools/crs_definition.dart';
import 'map_scale.dart';

/// Top-left overlay: centre coordinates, telemetry (recording icon, scale,
/// zoom, scale bar) and, with a «Задать цель» target, its distance and
/// azimuth. Each part follows its menu toggle; nothing shown → no block.
class InfoPanel extends StatelessWidget {
  const InfoPanel({
    super.key,
    required this.center,
    required this.zoom,
    this.zoomForLevelIndicator,
    this.target,
    required this.recording,
    required this.toggles,
    this.units = const UnitSettings(),
    this.size = StatusPanelSize.medium,
    this.background = const Color(0xFFFFFFFF),
    this.earthRadiusMeters = 6371000,
    this.targetStatus,
    this.coordinateSystem,
    this.coordinateCrs,
    this.coordinatePrecision,
    this.additionalCoordinateSystem = 'none',
    this.additionalCoordinateCrs,
    this.additionalCoordinatesVisible = true,
    this.onSettings,
    this.languageCode = 'ru',
  });

  final LatLng center;
  final double zoom;
  final double? zoomForLevelIndicator;
  final LatLng? target;
  final bool recording;
  final Map<MenuToggle, bool> toggles;
  final UnitSettings units;
  final StatusPanelSize size;
  final Color background;
  final double earthRadiusMeters;
  final bool? targetStatus;
  final String? coordinateSystem;
  final CrsDefinition? coordinateCrs, additionalCoordinateCrs;
  final int? coordinatePrecision;
  final String additionalCoordinateSystem;
  final bool additionalCoordinatesVisible;
  final VoidCallback? onSettings;
  final String languageCode;

  bool _on(MenuToggle toggle) => toggles[toggle] ?? toggle.defaultValue;

  @override
  Widget build(BuildContext context) {
    final scale = size.scale;
    final dark = ThemeData.estimateBrightnessForColor(Color.alphaBlend(background, Colors.white)) == Brightness.dark;
    final textColor = dark ? Colors.white : const Color(0xFF16181A);
    final style = TextStyle(color: textColor, fontSize: 14 * scale, fontWeight: FontWeight.w500);
    final lines = <Widget>[];

    if (_on(MenuToggle.settingsCenterCoordinates)) {
      final text = formatMapCoordinates(
        center.latitude,
        center.longitude,
        coordinateSystem ?? (_on(MenuToggle.settingsSk42Grid) ? 'sk42' : 'wgs84'),
        precision: coordinatePrecision,
        crs: coordinateCrs,
      );
      lines.add(
        Text(
          text,
          key: const Key('info_line_coordinates'),
          style: style.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    }
    if (additionalCoordinatesVisible && additionalCoordinateSystem != 'none') {
      final extra = formatMapCoordinates(
        center.latitude,
        center.longitude,
        additionalCoordinateSystem,
        precision: coordinatePrecision,
        crs: additionalCoordinateCrs,
      );
      lines.add(
        Text(
          extra,
          key: const Key('info_line_additional_coordinates'),
          style: style.copyWith(color: dark ? const Color(0xFF90CAF9) : const Color(0xFF1976D2)),
        ),
      );
    }

    final showTrack = recording && _on(MenuToggle.positioningRecordingStatus);
    final showScale = _on(MenuToggle.mapsMapScale);
    final showBar = _on(MenuToggle.mapsScaleBar);
    if (showTrack || showScale || showBar) {
      final bar = scaleBar(zoom, center.latitude, units: units, languageCode: languageCode);
      lines.add(
        // Wrap, not Row: with a large system font the scale, zoom and bar
        // move to the next line instead of overflowing a narrow screen.
        Wrap(
          key: const Key('info_line_telemetry'),
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            if (showTrack) Icon(Icons.timeline, key: const Key('info_track_icon'), size: 18 * scale, color: textColor),
            if (showScale) ...[
              Text(scaleText(zoom, center.latitude), key: const Key('info_scale_text'), style: style),
              Text(zoomText(zoomForLevelIndicator ?? zoom), key: const Key('info_zoom_text'), style: style),
            ],
            if (showBar)
              Column(
                key: const Key('info_scale_bar'),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bar.label, style: style.copyWith(fontSize: 12 * scale)),
                  Container(
                    width: bar.widthDp,
                    height: 4,
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(color: textColor, width: 1.5),
                        right: BorderSide(color: textColor, width: 1.5),
                        bottom: BorderSide(color: textColor, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      );
    }

    final target = this.target;
    if (target != null && (targetStatus ?? _on(MenuToggle.waypointsTargetStatus))) {
      final meters = distanceMeters(
        center.latitude,
        center.longitude,
        target.latitude,
        target.longitude,
        earthRadiusMeters: earthRadiusMeters,
      );
      final azimuth = meters == 0
          ? 0.0
          : bearingDegrees(center.latitude, center.longitude, target.latitude, target.longitude);
      lines.add(
        Wrap(
          key: const Key('info_line_target'),
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            AppIcon(AppIcons.flag, size: 18 * scale, color: textColor),
            Text(
              '→ ${formatDistance(meters, units, languageCode: languageCode)} ${formatBearing(bearingFromNorth(azimuth, center.latitude, center.longitude, units.northReference, coordinateSystem: coordinateSystem ?? 'wgs84'), units, languageCode: languageCode)}',
              style: style,
            ),
          ],
        ),
      );
    }

    if (lines.isEmpty && onSettings == null) return const SizedBox.shrink();
    return Container(
      key: const Key('info_panel'),
      padding: EdgeInsets.symmetric(horizontal: 12 * scale, vertical: 8 * scale),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < lines.length; i++) ...[if (i > 0) const SizedBox(height: 4), lines[i]],
              ],
            ),
          ),
          if (onSettings != null)
            IconButton(
              key: const Key('info_settings_button'),
              tooltip: (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).openSettings,
              onPressed: onSettings,
              icon: Icon(Icons.settings_outlined, size: 20 * scale, color: textColor),
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
        ],
      ),
    );
  }
}
