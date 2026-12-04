import '../map/tools/crs_definition.dart';

/// Persisted target-line configuration. Distances are stored in SI units.
/// Stable format IDs; the additional formats preserve existing user selections.
enum LocationFormat {
  decimalDegrees('dd', 'wgs84'),
  degreesDecimalMinutes('ddm', 'wgs84_dm'),
  degreesMinutesSeconds('dms', 'wgs84_dms'),
  utm('utm', 'utm'),
  mgrs('mgrs', 'mgrs'),
  sk42('sk42', 'sk42'),
  pulkovo42D('pulkovo42_d', 'pulkovo42_d'),
  pulkovo42Dm('pulkovo42_dm', 'pulkovo42_dm'),
  pulkovo42Dms('pulkovo42_dms', 'pulkovo42_dms'),
  openLocationCode('open_location_code', 'open_location_code'),
  geoUri('geo_uri', 'geo_uri'),
  geohash('geohash', 'geohash'),
  maidenhead('maidenhead', 'maidenhead'),
  worldMercator('world_mercator', 'world_mercator'),
  pseudoMercator('pseudo_mercator', 'pseudo_mercator');

  const LocationFormat(this.key, this.legacyId);
  final String key;
  final String legacyId;
  static LocationFormat? parse(Object? value) {
    for (final format in values) {
      if (value == format.key || value == format.legacyId) return format;
    }
    return null;
  }
}

enum DistanceUnit {
  metricAuto,
  imperial,
  nautical,
  metricFeetAltitude,
  englishFeetMiles,
  englishDecimalMiles,
  englishFeetYardsMiles,
  englishChains,
  englishMetricAltitude,
  englishMetersMiles,
  nauticalMeters,
  nauticalFeet,
  // Legacy values remain readable for existing settings files.
  kilometers, feet, miles,
}

enum AreaUnit { metric, metricAres, metricHectares, english, englishYards, nauticalMetric, nauticalFeet }

enum BearingUnit {
  degrees,
  degreesSigned,
  quadrants,
  gradians,
  gradiansSigned,
  milsExact,
  mils,
  milsWarsaw,
  milsSwedish,
}

enum NorthReference { trueNorth, gridNorth, magneticNorth }

enum PressureUnit { hectopascals, millimetersMercury, inchesMercury }

enum SlopeUnit { percent, degrees, milsExact, milsNato, milsWarsaw, milsSwedish, glideRatio }

enum LinePattern { solid, dashed, dotted }

enum LabelPosition { right, left, top }

enum MapDetailLevel {
  veryLow(4),
  low(3),
  medium(2),
  high(1.5),
  veryHigh(1);

  const MapDetailLevel(this.imageScale);
  final double imageScale;
}

enum MarkerSize { verySmall, small, medium, large, veryLarge }

enum StatusPanelSize {
  verySmall(.75),
  small(.875),
  medium(1),
  large(1.125),
  veryLarge(1.25);

  const StatusPanelSize(this.scale);
  final double scale;
}

class TargetLineSettings {
  static const defaultColor = '#C82995';

  const TargetLineSettings({
    this.visible = true,
    this.color = defaultColor,
    this.widthDp = 2.5,
    this.pattern = LinePattern.solid,
    this.dashDp = 8,
    this.gapDp = 4,
    this.dotRadiusDp = 7,
    this.labelOffsetDp = 6,
  });
  final bool visible;
  final String color;
  final double widthDp;
  final LinePattern pattern;
  final double dashDp;
  final double gapDp;
  final double dotRadiusDp;
  final double labelOffsetDp;

  /// Legacy RGB stays opaque. ARGB carries the color picker’s opacity.
  int get colorArgb => int.parse(color.substring(1), radix: 16) | (color.length == 7 ? 0xFF000000 : 0);

  TargetLineSettings copyWith({
    bool? visible,
    String? color,
    double? widthDp,
    LinePattern? pattern,
    double? dashDp,
    double? gapDp,
    double? dotRadiusDp,
    double? labelOffsetDp,
  }) => TargetLineSettings(
    visible: visible ?? this.visible,
    color: color ?? this.color,
    widthDp: widthDp ?? this.widthDp,
    pattern: pattern ?? this.pattern,
    dashDp: dashDp ?? this.dashDp,
    gapDp: gapDp ?? this.gapDp,
    dotRadiusDp: dotRadiusDp ?? this.dotRadiusDp,
    labelOffsetDp: labelOffsetDp ?? this.labelOffsetDp,
  );

  Map<String, Object> toJson() => {
    'visible': visible,
    'color': color,
    'width_dp': widthDp,
    'pattern': pattern.name,
    'dash_dp': dashDp,
    'gap_dp': gapDp,
    'dot_radius_dp': dotRadiusDp,
    'label_offset_dp': labelOffsetDp,
  };
}

class UnitSettings {
  const UnitSettings({
    this.distance = DistanceUnit.metricAuto,
    this.area = AreaUnit.metric,
    this.bearing = BearingUnit.degrees,
    this.slope = SlopeUnit.percent,
    this.pressure = PressureUnit.hectopascals,
    this.northReference = NorthReference.trueNorth,
    this.shortPrecision = 1,
    this.longPrecision = 2,
    this.bearingPrecision = 1,
  });
  final DistanceUnit distance;
  final AreaUnit area;
  final BearingUnit bearing;
  final SlopeUnit slope;
  final PressureUnit pressure;
  final NorthReference northReference;
  final int shortPrecision;
  final int longPrecision;
  final int bearingPrecision;

  UnitSettings copyWith({
    DistanceUnit? distance,
    AreaUnit? area,
    BearingUnit? bearing,
    SlopeUnit? slope,
    PressureUnit? pressure,
    NorthReference? northReference,
    int? shortPrecision,
    int? longPrecision,
    int? bearingPrecision,
  }) => UnitSettings(
    distance: distance ?? this.distance,
    area: area ?? this.area,
    bearing: bearing ?? this.bearing,
    slope: slope ?? this.slope,
    pressure: pressure ?? this.pressure,
    northReference: northReference ?? this.northReference,
    shortPrecision: shortPrecision ?? this.shortPrecision,
    longPrecision: longPrecision ?? this.longPrecision,
    bearingPrecision: bearingPrecision ?? this.bearingPrecision,
  );
  Map<String, Object> toJson() => {
    'distance': distance == DistanceUnit.metricAuto ? 'metric_auto' : distance.name,
    'area': area.name,
    'bearing': bearing.name,
    'slope': slope.name,
    'pressure': pressure.name,
    'north_reference': northReference.name,
    'short_precision': shortPrecision,
    'long_precision': longPrecision,
    'bearing_precision': bearingPrecision,
  };
}

const _unchangedSecondaryFormat = Object();

class MenuBarStyle {
  const MenuBarStyle({double position = 0, this.size = 1, this.transparency = 0, this.rounding = 2})
    : position = position >= .5 ? 1 : 0;

  static const int steps = 6;
  final double position;
  final int size;
  final int transparency;
  final int rounding;

  bool get onRight => position == 1;
  double get scale => .88 + size * .12;
  double get opacity => 1 - transparency / steps;
  double get cornerRadius => rounding * 6.0;

  MenuBarStyle copyWith({double? position, int? size, int? transparency, int? rounding}) => MenuBarStyle(
    position: position ?? this.position,
    size: size ?? this.size,
    transparency: transparency ?? this.transparency,
    rounding: rounding ?? this.rounding,
  );
}

class ZoomControlSettings {
  const ZoomControlSettings({
    this.buttons = true,
    this.slider = false,
    this.volume = true,
    this.snap = true,
    this.holdDetail = false,
  });

  final bool buttons;
  final bool slider;
  final bool volume;
  final bool snap;
  final bool holdDetail;
}

enum GridDensity {
  low(2, 80),
  medium(5, 160),
  high(10, 320);

  const GridDensity(this.subdivisions, this.cellBudget);
  final int subdivisions;
  final int cellBudget;
}

enum LongPressMapAction {
  mapOnly,
  target,
  screensaver,
  detailUp,
  detailDown,
  waypoint,
  photo,
  audio;

  static const groups = [
    [mapOnly, target, screensaver],
    [detailUp, detailDown],
    [waypoint, photo, audio],
  ];

  static const _exclusiveActions = [
    [mapOnly, screensaver],
    [screensaver, detailUp, detailDown],
    [waypoint, photo, audio],
  ];

  bool conflictsWith(LongPressMapAction other) =>
      this != other && _exclusiveActions.any((choices) => choices.contains(this) && choices.contains(other));
}

class DisplaySettings {
  static const int defaultMarkerColorArgb = 0xFF9145E7;

  const DisplaySettings({
    this.targetStatus = true,
    this.labelPosition = LabelPosition.right,
    this.labelFontSize = 14,
    this.centerCoordinates = true,
    String coordinateSystem = 'wgs84',
    this.coordinateCrs,
    this.coordinatePrecision,
    String additionalCoordinateSystem = 'none',
    this.additionalCoordinateCrs,
    this.additionalCoordinatesVisible = true,
    this.nightMode = false,
    this.hideStatusBar = true,
    this.showOnLockScreen = false,
    this.keepScreenOn = false,
    this.confirmExit = false,
    this.circularScale = false,
    this.mapDetailLevel = MapDetailLevel.high,
    this.statusPanelSize = StatusPanelSize.medium,
    this.statusPanelArgb = 0xFFFFFFFF,
    this.menuBarStyle = const MenuBarStyle(),
    this.coordinateGridVisible = false,
    this.gridDensity = GridDensity.medium,
    this.gridAuxiliaryLabels = true,
    this.secondaryCoordinateGridVisible = false,
    this.zoomControls = const ZoomControlSettings(),
    this.pinchZoomEnabled = true,
    this.rotateGesture = true,
    this.perspectiveEnabled = true,
    this.tripComputerAutoStart = true,
    this.markerSize = MarkerSize.medium,
    this.trackTimeBounds = true,
    this.trackEvents = true,
    this.markerOutlines = true,
    this.markerShadows = true,
    this.markerColorArgb = defaultMarkerColorArgb,
    this.longPressMapOnly = true,
    this.longPressTarget = false,
    this.longPressWaypoint = false,
    this.longPressScreensaver = false,
    this.longPressDetailUp = false,
    this.longPressDetailDown = false,
    this.longPressPhoto = false,
    this.longPressAudio = false,
  }) : _coordinateSystem = coordinateSystem,
       _additionalCoordinateSystem = additionalCoordinateSystem;
  final bool targetStatus;
  final LabelPosition labelPosition;
  final double labelFontSize;
  final bool centerCoordinates;
  final String _coordinateSystem;
  final CrsDefinition? coordinateCrs;
  String get coordinateSystem => coordinateCrs?.id ?? _coordinateSystem;
  final int? coordinatePrecision;
  LocationFormat get locationFormat => LocationFormat.parse(coordinateSystem) ?? LocationFormat.decimalDegrees;
  final String _additionalCoordinateSystem;
  final CrsDefinition? additionalCoordinateCrs;
  String get additionalCoordinateSystem => additionalCoordinateCrs?.id ?? _additionalCoordinateSystem;
  LocationFormat? get secondaryLocationFormat =>
      additionalCoordinateSystem == 'none' ? null : LocationFormat.parse(additionalCoordinateSystem);
  final bool additionalCoordinatesVisible;
  final bool nightMode;
  final bool hideStatusBar;
  final bool showOnLockScreen;
  final bool keepScreenOn;
  final bool confirmExit;
  final bool circularScale;
  final MapDetailLevel mapDetailLevel;
  final StatusPanelSize statusPanelSize;
  final int statusPanelArgb;
  final MenuBarStyle menuBarStyle;
  final bool coordinateGridVisible;
  final GridDensity gridDensity;
  final bool gridAuxiliaryLabels;
  final bool secondaryCoordinateGridVisible;
  final ZoomControlSettings zoomControls;
  final bool pinchZoomEnabled;
  final bool rotateGesture;
  final bool perspectiveEnabled;
  final bool tripComputerAutoStart;
  final MarkerSize markerSize;
  final bool trackTimeBounds;
  final bool trackEvents;
  final bool markerOutlines;
  final bool markerShadows;
  final int markerColorArgb;
  final bool longPressMapOnly;
  final bool longPressTarget;
  final bool longPressWaypoint;
  final bool longPressScreensaver;
  final bool longPressDetailUp;
  final bool longPressDetailDown;
  final bool longPressPhoto;
  final bool longPressAudio;

  bool get longPressChangesDetail => longPressDetailUp || longPressDetailDown;

  bool get hasLongPressReleaseAction =>
      longPressTarget || longPressWaypoint || longPressScreensaver || longPressPhoto || longPressAudio;

  Set<LongPressMapAction> get longPressActions => {
    if (longPressMapOnly) LongPressMapAction.mapOnly,
    if (longPressTarget) LongPressMapAction.target,
    if (longPressScreensaver) LongPressMapAction.screensaver,
    if (longPressDetailUp) LongPressMapAction.detailUp,
    if (longPressDetailDown) LongPressMapAction.detailDown,
    if (longPressWaypoint) LongPressMapAction.waypoint,
    if (longPressPhoto) LongPressMapAction.photo,
    if (longPressAudio) LongPressMapAction.audio,
  };

  DisplaySettings setLongPressAction(LongPressMapAction action, bool enabled) {
    final actions = longPressActions;
    if (enabled) {
      actions.removeWhere(action.conflictsWith);
      actions.add(action);
    } else {
      actions.remove(action);
      if (actions.isEmpty) return this;
    }

    return _withLongPressActions(actions);
  }

  DisplaySettings normalizeLongPressActions() {
    final configured = longPressActions;
    final allowed = <LongPressMapAction>{};
    // For older configurations, keep the first compatible action in menu order.
    for (final action in configured) {
      if (!allowed.any(action.conflictsWith)) allowed.add(action);
    }
    if (allowed.isEmpty) allowed.add(LongPressMapAction.mapOnly);
    return allowed.length == configured.length ? this : _withLongPressActions(allowed);
  }

  DisplaySettings _withLongPressActions(Set<LongPressMapAction> actions) => copyWith(
    longPressMapOnly: actions.contains(LongPressMapAction.mapOnly),
    longPressTarget: actions.contains(LongPressMapAction.target),
    longPressScreensaver: actions.contains(LongPressMapAction.screensaver),
    longPressDetailUp: actions.contains(LongPressMapAction.detailUp),
    longPressDetailDown: actions.contains(LongPressMapAction.detailDown),
    longPressWaypoint: actions.contains(LongPressMapAction.waypoint),
    longPressPhoto: actions.contains(LongPressMapAction.photo),
    longPressAudio: actions.contains(LongPressMapAction.audio),
  );

  DisplaySettings copyWith({
    bool? targetStatus,
    LabelPosition? labelPosition,
    double? labelFontSize,
    bool? centerCoordinates,
    String? coordinateSystem,
    Object? coordinateCrs = _unchangedSecondaryFormat,
    int? coordinatePrecision,
    LocationFormat? locationFormat,
    String? additionalCoordinateSystem,
    Object? additionalCoordinateCrs = _unchangedSecondaryFormat,
    Object? secondaryLocationFormat = _unchangedSecondaryFormat,
    bool? additionalCoordinatesVisible,
    bool? nightMode,
    bool? hideStatusBar,
    bool? showOnLockScreen,
    bool? keepScreenOn,
    bool? confirmExit,
    bool? circularScale,
    MapDetailLevel? mapDetailLevel,
    StatusPanelSize? statusPanelSize,
    int? statusPanelArgb,
    MenuBarStyle? menuBarStyle,
    bool? coordinateGridVisible,
    GridDensity? gridDensity,
    bool? gridAuxiliaryLabels,
    bool? secondaryCoordinateGridVisible,
    ZoomControlSettings? zoomControls,
    bool? pinchZoomEnabled,
    bool? rotateGesture,
    bool? perspectiveEnabled,
    bool? tripComputerAutoStart,
    MarkerSize? markerSize,
    bool? trackTimeBounds,
    bool? trackEvents,
    bool? markerOutlines,
    bool? markerShadows,
    int? markerColorArgb,
    bool? longPressMapOnly,
    bool? longPressTarget,
    bool? longPressWaypoint,
    bool? longPressScreensaver,
    bool? longPressDetailUp,
    bool? longPressDetailDown,
    bool? longPressPhoto,
    bool? longPressAudio,
  }) => DisplaySettings(
    targetStatus: targetStatus ?? this.targetStatus,
    labelPosition: labelPosition ?? this.labelPosition,
    labelFontSize: labelFontSize ?? this.labelFontSize,
    centerCoordinates: centerCoordinates ?? this.centerCoordinates,
    coordinateSystem:
        locationFormat?.legacyId ?? coordinateSystem ?? LocationFormat.parse(_coordinateSystem)?.legacyId ?? 'wgs84',
    coordinateCrs: !identical(coordinateCrs, _unchangedSecondaryFormat)
        ? coordinateCrs as CrsDefinition?
        : (coordinateSystem != null || locationFormat != null ? null : this.coordinateCrs),
    coordinatePrecision: coordinatePrecision ?? this.coordinatePrecision,
    additionalCoordinateSystem: identical(secondaryLocationFormat, _unchangedSecondaryFormat)
        ? additionalCoordinateSystem ?? LocationFormat.parse(_additionalCoordinateSystem)?.legacyId ?? 'none'
        : (secondaryLocationFormat as LocationFormat?)?.legacyId ?? 'none',
    additionalCoordinateCrs: !identical(additionalCoordinateCrs, _unchangedSecondaryFormat)
        ? additionalCoordinateCrs as CrsDefinition?
        : (additionalCoordinateSystem != null || !identical(secondaryLocationFormat, _unchangedSecondaryFormat)
              ? null
              : this.additionalCoordinateCrs),
    additionalCoordinatesVisible: additionalCoordinatesVisible ?? this.additionalCoordinatesVisible,
    nightMode: nightMode ?? this.nightMode,
    hideStatusBar: hideStatusBar ?? this.hideStatusBar,
    showOnLockScreen: showOnLockScreen ?? this.showOnLockScreen,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
    confirmExit: confirmExit ?? this.confirmExit,
    circularScale: circularScale ?? this.circularScale,
    mapDetailLevel: mapDetailLevel ?? this.mapDetailLevel,
    statusPanelSize: statusPanelSize ?? this.statusPanelSize,
    statusPanelArgb: statusPanelArgb ?? this.statusPanelArgb,
    menuBarStyle: menuBarStyle ?? this.menuBarStyle,
    coordinateGridVisible: coordinateGridVisible ?? this.coordinateGridVisible,
    gridDensity: gridDensity ?? this.gridDensity,
    gridAuxiliaryLabels: gridAuxiliaryLabels ?? this.gridAuxiliaryLabels,
    secondaryCoordinateGridVisible: secondaryCoordinateGridVisible ?? this.secondaryCoordinateGridVisible,
    zoomControls: zoomControls ?? this.zoomControls,
    pinchZoomEnabled: pinchZoomEnabled ?? this.pinchZoomEnabled,
    rotateGesture: rotateGesture ?? this.rotateGesture,
    perspectiveEnabled: perspectiveEnabled ?? this.perspectiveEnabled,
    tripComputerAutoStart: tripComputerAutoStart ?? this.tripComputerAutoStart,
    markerSize: markerSize ?? this.markerSize,
    trackTimeBounds: trackTimeBounds ?? this.trackTimeBounds,
    trackEvents: trackEvents ?? this.trackEvents,
    markerOutlines: markerOutlines ?? this.markerOutlines,
    markerShadows: markerShadows ?? this.markerShadows,
    markerColorArgb: markerColorArgb ?? this.markerColorArgb,
    longPressMapOnly: longPressMapOnly ?? this.longPressMapOnly,
    longPressTarget: longPressTarget ?? this.longPressTarget,
    longPressWaypoint: longPressWaypoint ?? this.longPressWaypoint,
    longPressScreensaver: longPressScreensaver ?? this.longPressScreensaver,
    longPressDetailUp: longPressDetailUp ?? this.longPressDetailUp,
    longPressDetailDown: longPressDetailDown ?? this.longPressDetailDown,
    longPressPhoto: longPressPhoto ?? this.longPressPhoto,
    longPressAudio: longPressAudio ?? this.longPressAudio,
  );
  Map<String, Object?> toJson() => {
    'target_status': targetStatus,
    'label_position': labelPosition.name,
    'label_font_size': labelFontSize,
    'center_coordinates': centerCoordinates,
    'location_format': coordinateCrs?.id ?? locationFormat.key,
    if (coordinateCrs != null) 'location_crs': coordinateCrs!.toJson(),
    if (coordinatePrecision != null) 'coordinate_precision': coordinatePrecision!,
    'secondary_location_format': additionalCoordinateCrs?.id ?? secondaryLocationFormat?.key,
    if (additionalCoordinateCrs != null) 'secondary_location_crs': additionalCoordinateCrs!.toJson(),
    'additional_coordinates_visible': additionalCoordinatesVisible,
    'night_mode': nightMode,
    'hide_status_bar': hideStatusBar,
    'show_on_lock_screen': showOnLockScreen,
    'keep_screen_on': keepScreenOn,
    'confirm_exit': confirmExit,
    'circular_scale': circularScale,
    'map_detail_level': mapDetailLevel.name,
    'status_panel_size': statusPanelSize.name,
    'menu_bar_position': menuBarStyle.position,
    'menu_bar_size': menuBarStyle.size,
    'menu_bar_transparency': menuBarStyle.transparency,
    'menu_bar_rounding': menuBarStyle.rounding,
    'status_panel_color': '#${statusPanelArgb.toRadixString(16).padLeft(8, '0').toUpperCase()}',
    'coordinate_grid_visible': coordinateGridVisible,
    'grid_density': gridDensity.name,
    'grid_auxiliary_labels': gridAuxiliaryLabels,
    'secondary_coordinate_grid_visible': secondaryCoordinateGridVisible,
    'zoom_buttons': zoomControls.buttons,
    'zoom_slider': zoomControls.slider,
    'zoom_volume': zoomControls.volume,
    'zoom_snap': zoomControls.snap,
    'zoom_hold_detail': zoomControls.holdDetail,
    'pinch_zoom': pinchZoomEnabled,
    'rotate_gesture': rotateGesture,
    'perspective_map': perspectiveEnabled,
    'trip_computer_auto_start': tripComputerAutoStart,
    'marker_size': markerSize.name,
    'track_time_bounds': trackTimeBounds,
    'track_events': trackEvents,
    'marker_outlines': markerOutlines,
    'marker_shadows': markerShadows,
    'marker_color': '#${markerColorArgb.toRadixString(16).padLeft(8, '0').toUpperCase()}',
    'long_press_map_only': longPressMapOnly,
    'long_press_target': longPressTarget,
    'long_press_waypoint': longPressWaypoint,
    'long_press_screensaver': longPressScreensaver,
    'long_press_detail_up': longPressDetailUp,
    'long_press_detail_down': longPressDetailDown,
    'long_press_photo': longPressPhoto,
    'long_press_audio': longPressAudio,
  };
}

class AdvancedSettings {
  const AdvancedSettings({this.earthRadiusMeters = 6371000});
  final double earthRadiusMeters;
  AdvancedSettings copyWith({double? earthRadiusMeters}) =>
      AdvancedSettings(earthRadiusMeters: earthRadiusMeters ?? this.earthRadiusMeters);
  Map<String, Object> toJson() => {'earth_radius_m': earthRadiusMeters};
}

class SettingsConfig {
  const SettingsConfig({
    this.line = const TargetLineSettings(),
    this.units = const UnitSettings(),
    this.display = const DisplaySettings(),
    this.advanced = const AdvancedSettings(),
  });
  final TargetLineSettings line;
  final UnitSettings units;
  final DisplaySettings display;
  final AdvancedSettings advanced;

  SettingsConfig copyWith({
    TargetLineSettings? line,
    UnitSettings? units,
    DisplaySettings? display,
    AdvancedSettings? advanced,
  }) => SettingsConfig(
    line: line ?? this.line,
    units: units ?? this.units,
    display: display ?? this.display,
    advanced: advanced ?? this.advanced,
  );

  Map<String, Object> toJson() => {
    'schema_version': 1,
    '_documentation': documentation,
    'line': line.toJson(),
    'units': units.toJson(),
    'display': display.toJson(),
    'advanced': advanced.toJson(),
  };

  static const Map<String, String> documentation = {
    'line.visible': 'Показывать линию и точку цели.',
    'line.color': 'Цвет цели в формате #RRGGBB или #AARRGGBB с непрозрачностью.',
    'line.width_dp': 'Толщина линии: 0.5–12 dp.',
    'line.pattern': 'solid, dashed или dotted.',
    'line.dash_dp': 'Длина штриха: 1–40 dp.',
    'line.gap_dp': 'Интервал: 1–40 dp.',
    'line.dot_radius_dp': 'Радиус точки: 1–24 dp.',
    'line.label_offset_dp': 'Расстояние подписи от точки: 0–48 dp.',
    'units.distance': 'metric_auto, meters, kilometers, feet или miles.',
    'units.north_reference': 'trueNorth, gridNorth или magneticNorth.',
    'units.pressure': 'hectopascals, millimetersMercury или inchesMercury.',
    'units.slope': 'percent, degrees, milsExact, milsNato, milsWarsaw, milsSwedish или glideRatio.',
    'units.area': 'metric, metricAres, metricHectares, english, englishYards, nauticalMetric или nauticalFeet.',
    'units.bearing':
        'degrees, degreesSigned, quadrants, gradians, gradiansSigned, milsExact, mils, milsWarsaw, milsSwedish.',
    'units.short_precision': 'Знаков для метров и футов: 0–3.',
    'units.long_precision': 'Знаков для километров и миль: 0–3.',
    'units.bearing_precision': 'Знаков азимута: 0–3.',
    'display.confirm_exit': 'Запрашивать подтверждение при выходе из приложения.',
    'display.keep_screen_on': 'Не отключать экран при просмотре карты.',
    'display.show_on_lock_screen': 'Показывать приложение поверх системного экрана блокировки.',
    'display.hide_status_bar': 'Скрывать строку состояния на карте.',
    'display.target_status': 'Показывать расстояние и азимут цели.',
    'display.label_position': 'right, left или top относительно цели.',
    'display.label_font_size': 'Размер подписи: 10–28 sp.',
    'display.center_coordinates': 'Показывать координаты центра экрана.',
    'display.location_format': 'Формат координат: dd, ddm, dms, utm, mgrs, sk42 или другой поддерживаемый формат.',
    'display.secondary_location_format': 'Дополнительный формат координат или null.',
    'display.location_crs': 'Определение выбранной CRS из каталога или импорта; id совпадает с location_format.',
    'display.secondary_location_crs': 'Определение дополнительной CRS; id совпадает с secondary_location_format.',
    'display.additional_coordinates_visible': 'Показывать дополнительную строку координат.',
    'display.night_mode': 'Использовать тёмную тему интерфейса.',
    'display.circular_scale': 'Показывать круговую масштабную линейку.',
    'display.menu_bar_position': 'Расположение панели меню: 0 слева, 1 справа.',
    'display.menu_bar_size': 'Размер кнопок меню: 0–6.',
    'display.menu_bar_transparency': 'Прозрачность подложки панели меню: от 0 (непрозрачная) до 6 (прозрачная).',
    'display.menu_bar_rounding': 'Скругление панели и кнопок меню: 0–6.',
    'display.status_panel_size': 'Размер статус-панелей: verySmall, small, medium, large или veryLarge.',
    'display.status_panel_color': 'Цвет фона статус-панелей в формате #AARRGGBB.',
    'display.map_detail_level': 'Размер изображения карты: veryLow, low, medium, high или veryHigh.',
    'display.long_press_map_only': 'Показывать только карту во время удержания.',
    'display.long_press_target': 'Устанавливать или убирать цель долгим нажатием.',
    'display.long_press_waypoint': 'Создавать путевую точку долгим нажатием.',
    'display.long_press_screensaver': 'Включать скринсейвер долгим нажатием.',
    'display.long_press_detail_up': 'Повышать детализацию карты долгим нажатием.',
    'display.long_press_detail_down': 'Понижать детализацию карты долгим нажатием.',
    'display.long_press_photo': 'Создавать фототочку долгим нажатием.',
    'display.long_press_audio': 'Создавать аудиоточку долгим нажатием.',
    'display.grid_density': 'Плотность координатных сеток: low, medium или high.',
    'display.grid_auxiliary_labels': 'Показывать подписи вспомогательных линий координатных сеток.',
    'display.pinch_zoom': 'Масштабирование карты сведением и разведением двух пальцев.',
    'display.rotate_gesture': 'Поворот карты двумя пальцами.',
    'display.perspective_map': 'Наклон карты вертикальным движением двух пальцев.',
    'display.trip_computer_auto_start': 'Открывать путевой компьютер движением двух пальцев вниз по карте.',
    'display.marker_size': 'Размер меток на карте: verySmall, small, medium, large, veryLarge.',
    'display.marker_color': 'Основной цвет меток на карте в формате #AARRGGBB.',
    'display.track_time_bounds': 'Начало и конец записи трека на карте.',
    'display.track_events': 'События записанного трека на карте.',
    'display.marker_outlines': 'Контуры меток, отображаемых на карте.',
    'display.marker_shadows': 'Тени от меток, отображаемых на карте.',
    'advanced.earth_radius_m': 'Радиус сферы для расстояния: 6000000–7000000 м.',
  };

  /// Invalid fields fall back independently; unrecognized fields are reported.
  factory SettingsConfig.fromJson(
    Map<String, dynamic> json, {
    void Function(String)? onUnknown,
    void Function(String)? onInvalid,
  }) {
    void unknown(Map<String, dynamic> map, Set<String> keys, String prefix) {
      for (final key in map.keys) {
        if (!keys.contains(key)) onUnknown?.call('$prefix$key');
      }
    }

    Map<String, dynamic> section(String key, Set<String> keys) {
      final value = json[key];
      if (value == null) return {};
      if (value is! Map) {
        onInvalid?.call(key);
        return {};
      }
      final map = value.map((k, v) => MapEntry(k.toString(), v));
      unknown(map, keys, '$key.');
      return map;
    }

    T field<T>(
      Map<String, dynamic> map,
      String path,
      String key,
      T fallback,
      bool Function(Object?) valid,
      T Function(Object?) convert,
    ) {
      if (!map.containsKey(key)) return fallback;
      final value = map[key];
      if (!valid(value)) {
        onInvalid?.call('$path.$key');
        return fallback;
      }
      return convert(value);
    }

    bool boolean(Map<String, dynamic> m, String p, String k, bool d) =>
        field<bool>(m, p, k, d, (v) => v is bool, (v) => v as bool);
    double number(Map<String, dynamic> m, String p, String k, double d, double min, double max) =>
        field<double>(m, p, k, d, (v) => v is num && v.isFinite && v >= min && v <= max, (v) => (v as num).toDouble());
    int precision(Map<String, dynamic> m, String k, int d) =>
        field<int>(m, 'units', k, d, (v) => v is int && v >= 0 && v <= 3, (v) => v as int);
    T choice<T extends Enum>(Map<String, dynamic> m, String p, String k, T d, List<T> allowed) => field<T>(
      m,
      p,
      k,
      d,
      (v) =>
          v is String && (allowed.any((e) => e.name == v) || (p == 'units' && k == 'distance' && (v == 'metric_auto' || v == 'metric_m' || v == 'meters'))),
      (v) => allowed.firstWhere(
        (e) => e.name == (p == 'units' && k == 'distance' && (v == 'metric_auto' || v == 'metric_m' || v == 'meters') ? 'metricAuto' : v),
      ),
    );
    unknown(json, {'schema_version', '_documentation', 'line', 'units', 'display', 'advanced'}, '');
    final version = json['schema_version'];
    if (version != null && version != 1) onInvalid?.call('schema_version');
    final l = section('line', {
      'visible',
      'color',
      'width_dp',
      'pattern',
      'dash_dp',
      'gap_dp',
      'dot_radius_dp',
      'label_offset_dp',
    });
    final u = section('units', {'distance', 'area', 'bearing', 'slope', 'pressure', 'north_reference', 'short_precision', 'long_precision', 'bearing_precision'});
    final d = section('display', {
      'target_status',
      'label_position',
      'label_font_size',
      'center_coordinates',
      'coordinate_system',
      'location_format',
      'location_crs',
      'coordinate_precision',
      'additional_coordinate_system',
      'secondary_location_format',
      'secondary_location_crs',
      'additional_coordinates_visible',
      'night_mode',
      'hide_status_bar',
      'show_on_lock_screen',
      'keep_screen_on',
      'confirm_exit',
      'circular_scale',
      'map_detail_level',
      'status_panel_size',
      'menu_bar_position',
      'menu_bar_size',
      'menu_bar_transparency',
      'menu_bar_rounding',
      'status_panel_color',
      'coordinate_grid_visible',
      'grid_density',
      'grid_auxiliary_labels',
      'secondary_coordinate_grid_visible',
      'zoom_buttons',
      'zoom_slider',
      'zoom_volume',
      'zoom_snap',
      'zoom_hold_detail',
      'pinch_zoom',
      'rotate_gesture',
      'perspective_map',
      'trip_computer_auto_start',
      'marker_size',
      'marker_color',
      'track_time_bounds',
      'track_events',
      'marker_outlines',
      'marker_shadows',
      'long_press_map_only',
      'long_press_target',
      'long_press_waypoint',
      'long_press_screensaver',
      'long_press_detail_up',
      'long_press_detail_down',
      'long_press_photo',
      'long_press_audio',
    });
    final a = section('advanced', {'earth_radius_m'});
    CrsDefinition? readCrs(String formatKey, String definitionKey) {
      final raw = d[definitionKey];
      if (raw is! Map) return null;
      try {
        final crs = CrsDefinition.fromJson(Map<String, dynamic>.from(raw));
        if (!crs.available || d[formatKey] != crs.id) return null;
        crs.validate();
        return crs;
      } catch (_) {
        return null;
      }
    }

    final primaryCrs = readCrs('location_format', 'location_crs');
    final secondaryCrs = readCrs('secondary_location_format', 'secondary_location_crs');
    const defaults = SettingsConfig();
    const menuDefaults = MenuBarStyle();
    int menuStep(String key, int fallback) =>
        field<int>(d, 'display', key, fallback, (v) => v is int && v >= 0 && v <= MenuBarStyle.steps, (v) => v as int);
    final configuredMapOnly = boolean(d, 'display', 'long_press_map_only', defaults.display.longPressMapOnly);
    final configuredTarget = boolean(d, 'display', 'long_press_target', defaults.display.longPressTarget);
    final configuredWaypoint = boolean(d, 'display', 'long_press_waypoint', defaults.display.longPressWaypoint);
    final configuredScreensaver = boolean(d, 'display', 'long_press_screensaver', defaults.display.longPressScreensaver);
    final configuredDetailUp = boolean(d, 'display', 'long_press_detail_up', defaults.display.longPressDetailUp);
    final configuredDetailDown = boolean(d, 'display', 'long_press_detail_down', defaults.display.longPressDetailDown);
    final configuredPhoto = boolean(d, 'display', 'long_press_photo', defaults.display.longPressPhoto);
    final configuredAudio = boolean(d, 'display', 'long_press_audio', defaults.display.longPressAudio);
    final parsed = SettingsConfig(
      line: TargetLineSettings(
        visible: boolean(l, 'line', 'visible', defaults.line.visible),
        color: field<String>(
          l,
          'line',
          'color',
          defaults.line.color,
          (v) => v is String && RegExp(r'^#(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(v),
          (v) => (v as String).toUpperCase(),
        ),
        widthDp: number(l, 'line', 'width_dp', defaults.line.widthDp, .5, 12),
        pattern: choice(l, 'line', 'pattern', defaults.line.pattern, LinePattern.values),
        dashDp: number(l, 'line', 'dash_dp', defaults.line.dashDp, 1, 40),
        gapDp: number(l, 'line', 'gap_dp', defaults.line.gapDp, 1, 40),
        dotRadiusDp: number(l, 'line', 'dot_radius_dp', defaults.line.dotRadiusDp, 1, 24),
        labelOffsetDp: number(l, 'line', 'label_offset_dp', defaults.line.labelOffsetDp, 0, 48),
      ),
      units: UnitSettings(
        distance: choice(u, 'units', 'distance', defaults.units.distance, DistanceUnit.values),
        area: choice(u, 'units', 'area', defaults.units.area, AreaUnit.values),
        bearing: choice(u, 'units', 'bearing', defaults.units.bearing, BearingUnit.values),
        slope: choice(u, 'units', 'slope', defaults.units.slope, SlopeUnit.values),
        pressure: choice(u, 'units', 'pressure', defaults.units.pressure, PressureUnit.values),
        northReference: choice(u, 'units', 'north_reference', defaults.units.northReference, NorthReference.values),
        shortPrecision: precision(u, 'short_precision', defaults.units.shortPrecision),
        longPrecision: precision(u, 'long_precision', defaults.units.longPrecision),
        bearingPrecision: precision(u, 'bearing_precision', defaults.units.bearingPrecision),
      ),
      display: DisplaySettings(
        targetStatus: boolean(d, 'display', 'target_status', defaults.display.targetStatus),
        labelPosition: choice(d, 'display', 'label_position', defaults.display.labelPosition, LabelPosition.values),
        labelFontSize: number(d, 'display', 'label_font_size', defaults.display.labelFontSize, 10, 28),
        centerCoordinates: boolean(d, 'display', 'center_coordinates', defaults.display.centerCoordinates),
        nightMode: boolean(d, 'display', 'night_mode', defaults.display.nightMode),
        hideStatusBar: boolean(d, 'display', 'hide_status_bar', defaults.display.hideStatusBar),
        showOnLockScreen: boolean(d, 'display', 'show_on_lock_screen', defaults.display.showOnLockScreen),
        keepScreenOn: boolean(d, 'display', 'keep_screen_on', defaults.display.keepScreenOn),
        confirmExit: boolean(d, 'display', 'confirm_exit', defaults.display.confirmExit),
        circularScale: boolean(d, 'display', 'circular_scale', defaults.display.circularScale),
        mapDetailLevel: d['map_detail_level'] == 'full'
            ? MapDetailLevel.veryHigh
            : choice(d, 'display', 'map_detail_level', defaults.display.mapDetailLevel, MapDetailLevel.values),
        gridDensity: choice(d, 'display', 'grid_density', defaults.display.gridDensity, GridDensity.values),
        gridAuxiliaryLabels: boolean(d, 'display', 'grid_auxiliary_labels', defaults.display.gridAuxiliaryLabels),
        coordinateGridVisible: boolean(d, 'display', 'coordinate_grid_visible', defaults.display.coordinateGridVisible),
        secondaryCoordinateGridVisible: boolean(
          d,
          'display',
          'secondary_coordinate_grid_visible',
          defaults.display.secondaryCoordinateGridVisible,
        ),
        menuBarStyle: MenuBarStyle(
          position: number(d, 'display', 'menu_bar_position', menuDefaults.position, 0, 1),
          size: menuStep('menu_bar_size', menuDefaults.size),
          transparency: menuStep('menu_bar_transparency', menuDefaults.transparency),
          rounding: menuStep('menu_bar_rounding', menuDefaults.rounding),
        ),
        statusPanelSize: choice(
          d, 'display', 'status_panel_size', defaults.display.statusPanelSize, StatusPanelSize.values,
        ),
        statusPanelArgb: field<int>(
          d,
          'display',
          'status_panel_color',
          defaults.display.statusPanelArgb,
          (v) => v is String && RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(v),
          (v) => int.parse((v as String).substring(1), radix: 16),
        ),
        zoomControls: ZoomControlSettings(
          buttons: boolean(d, 'display', 'zoom_buttons', defaults.display.zoomControls.buttons),
          slider: boolean(d, 'display', 'zoom_slider', defaults.display.zoomControls.slider),
          volume: boolean(d, 'display', 'zoom_volume', defaults.display.zoomControls.volume),
          snap: boolean(d, 'display', 'zoom_snap', defaults.display.zoomControls.snap),
          holdDetail: boolean(d, 'display', 'zoom_hold_detail', defaults.display.zoomControls.holdDetail),
        ),
        pinchZoomEnabled: boolean(d, 'display', 'pinch_zoom', defaults.display.pinchZoomEnabled),
        rotateGesture: boolean(d, 'display', 'rotate_gesture', defaults.display.rotateGesture),
        perspectiveEnabled: boolean(d, 'display', 'perspective_map', defaults.display.perspectiveEnabled),
        tripComputerAutoStart: boolean(d, 'display', 'trip_computer_auto_start', defaults.display.tripComputerAutoStart),
        markerSize: choice(d, 'display', 'marker_size', defaults.display.markerSize, MarkerSize.values),
        trackTimeBounds: boolean(d, 'display', 'track_time_bounds', defaults.display.trackTimeBounds),
        trackEvents: boolean(d, 'display', 'track_events', defaults.display.trackEvents),
        markerOutlines: boolean(d, 'display', 'marker_outlines', defaults.display.markerOutlines),
        markerShadows: boolean(d, 'display', 'marker_shadows', defaults.display.markerShadows),
        markerColorArgb: field<int>(
          d,
          'display',
          'marker_color',
          defaults.display.markerColorArgb,
          (v) => v is String && RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(v),
          (v) => int.parse((v as String).substring(1), radix: 16),
        ),
        longPressMapOnly: configuredMapOnly,
        longPressTarget: configuredTarget,
        longPressWaypoint: configuredWaypoint,
        longPressScreensaver: configuredScreensaver,
        longPressDetailUp: configuredDetailUp,
        longPressDetailDown: configuredDetailDown,
        longPressPhoto: configuredPhoto,
        longPressAudio: configuredAudio,
        coordinatePrecision: d.containsKey('coordinate_precision')
            ? field<int>(d, 'display', 'coordinate_precision', 6, (v) => v is int && v >= 0 && v <= 8, (v) => v as int)
            : null,
        coordinateSystem: field<String>(
          d,
          'display',
          d.containsKey('location_format') ? 'location_format' : 'coordinate_system',
          defaults.display.coordinateSystem,
          (v) => LocationFormat.parse(v) != null || (primaryCrs != null && v == primaryCrs.id),
          (v) => primaryCrs?.id ?? LocationFormat.parse(v)!.legacyId,
        ),
        coordinateCrs: primaryCrs,
        additionalCoordinateCrs: secondaryCrs,
        additionalCoordinatesVisible: boolean(
          d,
          'display',
          'additional_coordinates_visible',
          defaults.display.additionalCoordinatesVisible,
        ),
        additionalCoordinateSystem: d.containsKey('secondary_location_format')
            ? field<String>(
                d,
                'display',
                'secondary_location_format',
                'none',
                (v) => v == null || LocationFormat.parse(v) != null || (secondaryCrs != null && v == secondaryCrs.id),
                (v) => v == null ? 'none' : secondaryCrs?.id ?? LocationFormat.parse(v)!.legacyId,
              )
            : field<String>(
                d,
                'display',
                'additional_coordinate_system',
                'none',
                (v) => v == 'none' || LocationFormat.parse(v) != null,
                (v) => v == 'none' ? 'none' : LocationFormat.parse(v)!.legacyId,
              ),
      ),
      advanced: AdvancedSettings(
        earthRadiusMeters: number(
          a,
          'advanced',
          'earth_radius_m',
          defaults.advanced.earthRadiusMeters,
          6000000,
          7000000,
        ),
      ),
    );
    final display = parsed.display.normalizeLongPressActions();
    if (identical(display, parsed.display)) return parsed;
    onInvalid?.call('display.long_press_actions');
    return parsed.copyWith(display: display);
  }
}
