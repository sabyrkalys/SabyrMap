import 'package:maplibre_gl/maplibre_gl.dart';

import '../icons/icon_renderer.dart';
import '../l10n/app_localizations.dart';
import '../landmarks/map_data/landmark_features.dart';
import '../landmarks/models/landmark_file.dart';
import '../landmarks/models/shape_style.dart';
import '../settings/settings_model.dart';
import '../waypoints/waypoint_types.dart';
import 'geo_utils.dart';
import '../navigation/measure/measurement_format.dart';
import 'tools/map_search_results.dart' show SearchHighlight;

/// Значок метки для карты: файл из библиотеки и цвет → имя картинки,
/// уже добавленной в стиль; null — файла нет, точка рисуется кружком.
typedef LandmarkIconImage = Future<String?> Function(String fileName, String colorHex);

/// Метки на карте: один GeoJSON-источник из [LandmarkFeatures] и слои
/// поверх карт — заливки, линии, точки (кружок или значок), надписи.
///
/// Decision: рисует стиль карты, а не менеджеры аннотаций — тысяча меток
/// уходит на карту одним вызовом [update], а не тысячей addCircle.
/// Источник и слои живут в стиле: после каждой загрузки стиля их ставит
/// заново [attach]. Слои добавляются поверх всех, подложки и ортофото
/// встают под аннотации ([MapLibreLayerHost.annotationsBottomLayerId]),
/// то есть под метки.
class LandmarkLayer {
  LandmarkLayer(this._controller);

  final MapLibreMapController _controller;
  bool _attached = false;
  Future<void>? _attaching;

  /// Растёт с каждой новой загрузкой стиля ([detach]): подключение,
  /// начатое на прежнем стиле, не считается подключением к новому.
  int _style = 0;
  final _registeredMediaIcons = <String, (int, int)>{};
  final _registeredMeasurementArrows = <String, (int, int)>{};
  static const String defaultPhotoColor = '#000000';
  (MarkerSize, bool, bool)? _appliedAppearance;

  /// Пути меток по id объектов из последнего [update].
  List<String> _paths = const [];

  List<SearchHighlight>? _shownSearch;
  List<Circle> _searchCircles = const [];
  static const _searchSource = 'map-search-matches';
  static const _searchNames = 'map-search-names';

  static const String sourceId = 'landmarks';
  static const String fillLayerId = 'landmarks-fill';
  static const String outlineLayerId = 'landmarks-outline';
  static const String lineLayerId = 'landmarks-line';
  static const String lineOutlineLayerId = 'landmarks-line-outline';
  static const String lineShadowLayerId = 'landmarks-line-shadow';
  static const String haloLayerId = 'landmarks-halo';
  static const String dotLayerId = 'landmarks-dot';

  /// Невидимый круг побольше под каждой точкой: по кружку в 10 dp пальцем
  /// не попасть.
  static const String hitLayerId = 'landmarks-hit';
  static const String iconLayerId = 'landmarks-icon';
  static const String labelLayerId = 'landmarks-label';
  static const String measurementLabelLayerId = 'landmarks-measurement-label';
  static const String measurementArrowLayerId = 'landmarks-measurement-arrow';
  static const _measurementArrow = 'landmarks-measurement-arrow';
  static String _measurementArrowFor(String color) => '$_measurementArrow-${color.substring(1)}';
  static const _distanceMeasurement = [
    '==',
    ['get', 'measurement_mode'],
    'distance',
  ];

  static const trackTimeDotLayerId = 'landmarks-track-time-dot';
  static const trackTimeLabelLayerId = 'landmarks-track-time-label';
  static const trackEventShadowLayerId = 'landmarks-track-event-shadow';
  static const trackEventDotLayerId = 'landmarks-track-event-dot';
  static const trackEventLabelLayerId = 'landmarks-track-event-label';

  // Подписи статистики появляются только при детальном просмотре.
  static const double trackEventMinZoom = 17;

  /// Рисуемый сейчас маршрут или область ([updateDraft]) — свой источник
  /// поверх всех меток.
  static const String draftSourceId = 'landmarks-draft';
  static const String draftFillLayerId = 'landmarks-draft-fill';
  static const String draftLineLayerId = 'landmarks-draft-line';
  static const String draftVertexLayerId = 'landmarks-draft-vertex';

  /// Цвет рисуемого объекта: виден на снимках и не путается с метками.
  static const String draftColor = '#FF6D00';

  /// Слои, по которым нажатие находит метку.
  static const Set<String> tappableLayerIds = {
    fillLayerId,
    lineLayerId,
    dotLayerId,
    hitLayerId,
    iconLayerId,
    labelLayerId,
  };

  /// Диаметр кружка точки с обводкой, dp.
  static const double dotDiameter = 10;

  /// Диаметр точки маршрута или пути (она на линии — мельче), dp.
  static const double lineDotDiameter = 6;

  /// Точка лежит на линии маршрута или пути.
  static const List<Object> _onLine = [
    'in',
    ['get', 'type'],
    [
      'literal',
      ['route', 'track'],
    ],
  ];

  static double sizeScale(MarkerSize size) => switch (size) {
    MarkerSize.verySmall => 0.6,
    MarkerSize.small => 0.8,
    MarkerSize.medium => 1,
    MarkerSize.large => 1.2,
    MarkerSize.veryLarge => 1.6,
  };

  static const _color = ['get', 'paint_color'];
  static const _opacity = ['get', 'paint_opacity'];

  static Map<String, LayerProperties> styleProperties(MarkerSize size, {bool outlines = true, bool shadows = true}) {
    final scale = sizeScale(size);
    CircleLayerProperties pointShadow(Object radius) => CircleLayerProperties(
      circleRadius: radius,
      circleColor: '#FFFFFF',
      circleOpacity: shadows ? const ['*', 0.55, _opacity] : 0,
      circleBlur: 0.7,
    );
    CircleLayerProperties trackDot(Object color) => CircleLayerProperties(
      circleRadius: 3.5 * scale,
      circleColor: color,
      circleStrokeColor: '#212121',
      circleStrokeWidth: outlines ? 1.25 * scale : 0,
    );
    SymbolLayerProperties trackLabel({required bool event}) => SymbolLayerProperties(
      textField: const ['get', 'text'],
      textFont: labelFont,
      textSize: 11 * scale,
      textAnchor: event ? 'bottom-left' : 'top',
      textOffset: event ? const [0.45, -0.35] : const [0, 0.5],
      textColor: defaultLabelColor,
      textHaloColor: '#FFFFFF',
      textHaloWidth: 1.5 * scale,
    );
    return {
      trackTimeDotLayerId: trackDot(_color),
      trackTimeLabelLayerId: trackLabel(event: false),
      trackEventShadowLayerId: pointShadow(6 * scale),
      trackEventDotLayerId: trackDot(defaultLabelColor),
      trackEventLabelLayerId: trackLabel(event: true),
      outlineLayerId: LineLayerProperties(
        lineColor: _color,
        lineOpacity: _opacity,
        lineWidth: 2 * scale,
        lineJoin: 'round',
      ),
      lineLayerId: LineLayerProperties(
        lineColor: _color,
        lineOpacity: _opacity,
        lineWidth: 3 * scale,
        lineCap: 'round',
        lineJoin: 'round',
      ),
      lineShadowLayerId: LineLayerProperties(
        lineColor: '#000000',
        lineOpacity: shadows ? const ['*', 0.42, _opacity] : 0,
        lineWidth: 3 * scale,
        lineTranslate: [1.2 * scale, 1.6 * scale],
        lineTranslateAnchor: 'viewport',
        lineBlur: 0.9 * scale,
        lineJoin: 'round',
        lineCap: 'round',
      ),
      lineOutlineLayerId: LineLayerProperties(
        lineColor: '#212121',
        lineOpacity: outlines ? const ['*', 0.85, _opacity] : 0,
        lineWidth: 4.5 * scale,
        lineJoin: 'round',
        lineCap: 'round',
      ),
      haloLayerId: pointShadow(['case', _role(FeatureRole.trackTime), 6 * scale, _onLine, 5 * scale, 9 * scale]),
      dotLayerId: CircleLayerProperties(
        circleRadius: ['case', _onLine, 2.5 * scale, 4.5 * scale],
        circleColor: _color,
        circleOpacity: _opacity,
        circleStrokeOpacity: _opacity,
        circleStrokeColor: '#212121',
        circleStrokeWidth: outlines ? 0.5 * scale : 0,
      ),
      // Мелкие метки сохраняют ту же область нажатия.
      hitLayerId: CircleLayerProperties(
        circleRadius: scale > 1 ? 12 * scale : 12,
        circleColor: '#000000',
        circleOpacity: 0,
      ),
      iconLayerId: SymbolLayerProperties(
        iconImage: const ['get', 'icon_image'],
        iconSize: scale,
        iconOpacity: _opacity,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      measurementArrowLayerId: SymbolLayerProperties(
        iconImage: const ['get', 'measurement_arrow'],
        iconSize: scale,
        iconOpacity: _opacity,
        iconRotate: const ['get', 'measurement_bearing'],
        iconRotationAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      measurementLabelLayerId: SymbolLayerProperties(
        textField: const ['get', 'text'],
        textOpacity: _opacity,
        textRotate: const ['get', 'rotation'],
        textRotationAlignment: 'map',
        textAnchor: 'center',
        textOffset: const [0, 0],
        textFont: const ['Noto Sans Bold'],
        textLineHeight: 1.05,
        textSize: 16 * scale,
        textColor: '#FFFFFF',
        textHaloColor: '#212121',
        textHaloWidth: 1.5 * scale,
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
      labelLayerId: SymbolLayerProperties(
        textField: const ['get', 'text'],
        textAnchor: const [
          'coalesce',
          ['get', 'text_anchor'],
          'center',
        ],
        textOffset: const [
          'case',
          [
            '==',
            ['get', 'text_point'],
            true,
          ],
          [
            'literal',
            [0, .6],
          ],
          [
            'literal',
            [0, 0],
          ],
        ],
        textOpacity: _opacity,
        textFont: labelFont,
        textSize: [
          '*',
          [
            'coalesce',
            ['get', 'text_size'],
            14,
          ],
          scale,
        ],
        textRotate: const [
          'coalesce',
          ['get', 'rotation'],
          0,
        ],
        textRotationAlignment: 'map',
        textColor: _color,
        textHaloColor: '#FFFFFF',
        textHaloWidth: 1.5 * scale,
        textAllowOverlap: true,
        textIgnorePlacement: true,
      ),
    };
  }

  static (MarkerSize, bool, bool) _appearance(DisplaySettings display) =>
      (display.markerSize, display.markerOutlines, display.markerShadows);

  /// Обновляет оформление слоёв, сохраняя геометрию меток.
  Future<void> applyAppearance(DisplaySettings display) async {
    final appearance = _appearance(display);
    if (!_attached || _appliedAppearance == appearance) return;
    final version = _style;
    _appliedAppearance = null;
    final (size, outlines, shadows) = appearance;
    for (final entry in styleProperties(size, outlines: outlines, shadows: shadows).entries) {
      if (version != _style) return;
      await _controller.setLayerProperties(entry.key, entry.value);
    }
    if (version == _style) _appliedAppearance = appearance;
  }

  static List<Object> _role(FeatureRole role) => [
    '==',
    ['get', 'role'],
    role.name,
  ];

  /// Шрифт надписей: есть на сервере глифов ([LayerManager.glyphsUrl]).
  static const List<String> labelFont = ['Noto Sans Regular'];

  /// Цвет надписи без своего цвета.
  static const String defaultLabelColor = '#212121';

  bool get isAttached => _attached;

  /// Все слои снизу вверх.
  static const List<String> layerIds = [
    fillLayerId,
    lineShadowLayerId,
    lineOutlineLayerId,
    outlineLayerId,
    lineLayerId,
    haloLayerId,
    dotLayerId,
    hitLayerId,
    iconLayerId,
    labelLayerId,
    measurementLabelLayerId,
    measurementArrowLayerId,
    trackTimeDotLayerId,
    trackTimeLabelLayerId,
    trackEventShadowLayerId,
    trackEventDotLayerId,
    trackEventLabelLayerId,
    draftFillLayerId,
    draftLineLayerId,
    draftVertexLayerId,
    _searchNames,
  ];

  /// Источник и слои — после загрузки стиля. Повторный вызов на том же
  /// стиле ничего не делает; [detach] — стиль сменился.
  ///
  /// Decision: прежние слои и источник сначала снимаются. Стиль может
  /// сообщить о загрузке дважды, а уже добавленный слой MapLibre второй
  /// раз не принимает — без этого метки пропадали до перезапуска.
  Future<void> attach({DisplaySettings display = const DisplaySettings()}) {
    if (_attached) return Future.value();
    final previous = _attaching ?? Future.value();
    final next = previous.catchError((Object _) {}).then((_) => _attached ? null : _attach(_style, display));
    _attaching = next;
    return next.whenComplete(() {
      if (identical(_attaching, next)) _attaching = null;
    });
  }

  Future<void> _attach(int style, DisplaySettings display) async {
    final existing = await _controller.getLayerIds();
    for (final id in layerIds.reversed) {
      if (existing.contains(id)) await _controller.removeLayer(id);
    }
    final sources = await _controller.getSourceIds();
    for (final id in [sourceId, draftSourceId, _searchSource]) {
      if (sources.contains(id)) await _controller.removeSource(id);
    }
    await _controller.addGeoJsonSource(sourceId, LandmarkFeatures.collection(const []));
    await _controller.addGeoJsonSource(draftSourceId, LandmarkFeatures.collection(const []));
    const hasIcon = ['has', 'icon_image'];
    final dot = [
      'all',
      _role(FeatureRole.point),
      ['!', hasIcon],
    ];
    final trackOrRouteLine = ['all', _role(FeatureRole.line), _onLine];
    final (size, outlines, shadows) = _appearance(display);
    final paint = styleProperties(size, outlines: outlines, shadows: shadows);

    await _controller.addFillLayer(
      sourceId,
      fillLayerId,
      const FillLayerProperties(
        fillColor: _color,
        fillOpacity: [
          '*',
          [
            'coalesce',
            ['get', 'fill_opacity'],
            .2,
          ],
          _opacity,
        ],
      ),
      filter: _role(FeatureRole.fill),
    );
    for (final (id, filter) in [
      (lineShadowLayerId, trackOrRouteLine),
      (lineOutlineLayerId, trackOrRouteLine),
      (outlineLayerId, _role(FeatureRole.fill)),
      (lineLayerId, _role(FeatureRole.line)),
      (haloLayerId, ['any', dot, _role(FeatureRole.trackTime)]),
      (dotLayerId, dot),
      (hitLayerId, _role(FeatureRole.point)),
      (iconLayerId, ['all', _role(FeatureRole.point), hasIcon]),
      (
        labelLayerId,
        [
          'all',
          _role(FeatureRole.label),
          ['!', _distanceMeasurement],
        ],
      ),
      (measurementLabelLayerId, ['all', _role(FeatureRole.label), _distanceMeasurement]),
      // Direction heads have their own position beyond the centred label.
      (measurementArrowLayerId, _role(FeatureRole.measurementArrow)),
    ]) {
      await _controller.addLayer(
        sourceId,
        id,
        paint[id]!,
        filter: filter,
        enableInteraction: tappableLayerIds.contains(id),
      );
    }
    for (final (id, annotation) in [
      (trackTimeDotLayerId, FeatureRole.trackTime),
      (trackTimeLabelLayerId, FeatureRole.trackTime),
      (trackEventShadowLayerId, FeatureRole.trackEvent),
      (trackEventDotLayerId, FeatureRole.trackEvent),
      (trackEventLabelLayerId, FeatureRole.trackEvent),
    ]) {
      await _controller.addLayer(
        sourceId,
        id,
        paint[id]!,
        filter: _role(annotation),
        minzoom: annotation == FeatureRole.trackEvent ? trackEventMinZoom : null,
        enableInteraction: false,
      );
    }
    await _controller.addFillLayer(
      draftSourceId,
      draftFillLayerId,
      const FillLayerProperties(
        fillColor: [
          'coalesce',
          ['get', 'paint_color'],
          draftColor,
        ],
        fillOpacity: [
          'coalesce',
          ['get', 'fill_opacity'],
          .2,
        ],
      ),
      filter: _role(FeatureRole.fill),
      enableInteraction: false,
    );
    await _controller.addLineLayer(
      draftSourceId,
      draftLineLayerId,
      const LineLayerProperties(
        lineColor: [
          'coalesce',
          ['get', 'paint_color'],
          draftColor,
        ],
        lineWidth: 3,
        lineCap: 'round',
        lineJoin: 'round',
        lineDasharray: [2, 1],
      ),
      filter: _role(FeatureRole.line),
      enableInteraction: false,
    );
    // Последняя точка крупнее: от неё пойдёт следующий отрезок.
    await _controller.addCircleLayer(
      draftSourceId,
      draftVertexLayerId,
      const CircleLayerProperties(
        circleRadius: [
          'case',
          ['get', 'last'],
          4,
          3,
        ],
        circleColor: '#FFFFFF',
        circleStrokeColor: [
          'coalesce',
          ['get', 'paint_color'],
          draftColor,
        ],
        circleStrokeWidth: 1,
      ),
      filter: _role(FeatureRole.point),
      enableInteraction: false,
    );
    await _controller.addGeoJsonSource(_searchSource, LandmarkFeatures.collection(const []));
    await _controller.addLayer(
      _searchSource,
      _searchNames,
      const SymbolLayerProperties(
        textField: ['get', 'name'],
        textFont: labelFont,
        textSize: 13,
        textColor: '#212121',
        textAnchor: 'top',
        textOffset: [0, .9],
        textHaloColor: '#FFFFFF',
        textHaloWidth: 1.5,
        textIgnorePlacement: true,
      ),
      enableInteraction: false,
    );
    _shownSearch = const [];
    _attached = style == _style;
    if (_attached) _appliedAppearance = (size, outlines, shadows);
  }

  /// Стиль загружен заново: прежних источника и слоёв в нём больше нет.
  void detach() {
    _style++;
    _attached = false;
    _appliedAppearance = null;
    _paths = const [];
    _searchCircles = const [];
    _shownSearch = null;
  }

  /// Ставит на карту объекты [features] ([LandmarkFeatures.of]);
  /// [iconImage] даёт картинку значка точке со своим значком.
  Future<void> update(
    List<Map<String, dynamic>> features,
    LandmarkIconImage iconImage, {
    required DisplaySettings display,
    required UnitSettings units,
    required AppLocalizations labels,
    required double devicePixelRatio,
    bool showNames = true,
  }) async {
    if (!_attached) return;
    final style = _style;
    final arrowPixels = (14 * devicePixelRatio).round().clamp(14, 64);
    final arrowColors = <String>{
      for (final feature in features)
        if ((feature['properties'] as Map)['measurement_mode'] == 'distance' &&
            (feature['properties'] as Map)['role'] == FeatureRole.measurementArrow.name)
          paintStyle(feature['properties'] as Map<String, dynamic>, display.markerColorArgb).$1,
    };
    for (final color in arrowColors) {
      final sprite = _measurementArrowFor(color);
      if (_registeredMeasurementArrows[sprite] == (style, arrowPixels)) continue;
      final png = await renderMeasurementArrowBytes(
        arrowPixels,
        colorArgb: 0xFF000000 | int.parse(color.substring(1), radix: 16),
      );
      if (style != _style) return;
      await _controller.addImage(sprite, png);
      _registeredMeasurementArrows[sprite] = (style, arrowPixels);
    }
    final mediaImages = <String, String>{};
    final pixels = (22 * devicePixelRatio).round().clamp(22, 128);
    if (features.any((feature) => (feature['properties'] as Map)['waypoint_audio'] == true)) {
      const asset = 'microphone';
      const sprite = 'landmark-media-$asset';
      if (_registeredMediaIcons[asset] != (style, pixels)) {
        final png = await renderMediaMarkerBytes(asset, pixels);
        if (style != _style) return;
        await _controller.addImage(sprite, png);
        _registeredMediaIcons[asset] = (style, pixels);
      }
      mediaImages['waypoint_audio'] = sprite;
    }
    final photoImages = <String, String>{};
    for (final f in features) {
      final props = f['properties'] as Map<String, dynamic>;
      if (props['role'] != FeatureRole.point.name || props['user_icon'] != null || props['waypoint_photo'] != true) {
        continue;
      }
      final (color, _) = paintStyle(props, display.markerColorArgb);
      if (photoImages.containsKey(color)) continue;
      final key = 'camera|$color';
      final sprite = 'landmark-media-camera-$color';
      if (_registeredMediaIcons[key] != (style, pixels)) {
        final png = await renderMediaMarkerBytes('camera', pixels, colorHex: color);
        if (style != _style) return;
        await _controller.addImage(sprite, png);
        _registeredMediaIcons[key] = (style, pixels);
      }
      photoImages[color] = sprite;
    }
    final images = <String, String?>{};
    for (final f in features) {
      final props = f['properties'] as Map<String, dynamic>;
      final icon = props['user_icon'] as String?;
      if (icon == null || props['role'] != FeatureRole.point.name) continue;
      final (color, _) = paintStyle(props, display.markerColorArgb);
      final key = '$icon|$color';
      if (!images.containsKey(key)) images[key] = await iconImage(icon, color);
    }
    if (style != _style) return;
    final prepared = prepare(
      features,
      (icon, color) => images['$icon|$color'],
      photoIconImageForColor: (color) => photoImages[color],
      audioIconImage: mediaImages['waypoint_audio'],
      markerColorArgb: display.markerColorArgb,
      trackTimeBounds: display.trackTimeBounds,
      trackEvents: display.trackEvents,
      showNames: showNames,
      units: units,
      labels: labels,
      coordinateSystem: display.coordinateSystem,
    );
    await _controller.setGeoJsonSource(sourceId, LandmarkFeatures.collection(prepared.features));
    _paths = prepared.paths;
  }

  Future<void> updateSearchResults(List<SearchHighlight> results) async {
    if (!_attached || identical(results, _shownSearch)) return;
    final style = _style;
    _shownSearch = null;
    if (_searchCircles.isNotEmpty) {
      await _controller.removeCircles(_searchCircles);
      if (style != _style) return;
      _searchCircles = const [];
    }
    if (results.isNotEmpty) {
      final circles = await _controller.addCircles(searchResultCircles(results));
      if (style != _style) return;
      _searchCircles = circles;
    }
    await _controller.setGeoJsonSource(_searchSource, searchResultFeatures(results));
    if (style == _style) _shownSearch = results;
  }

  /// Batched annotations share the same native renderer as the location dot.
  static List<CircleOptions> searchResultCircles(List<SearchHighlight> results) => [
    for (final result in results)
      CircleOptions(
        geometry: result.point,
        circleRadius: 8,
        circleColor: '#00897B',
        circleOpacity: 1,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ),
  ];

  static Map<String, dynamic> searchResultFeatures(List<SearchHighlight> results) => LandmarkFeatures.collection([
    for (final (index, result) in results.indexed)
      {
        'type': 'Feature',
        'id': 'search-$index',
        'properties': {'name': result.name},
        'geometry': {
          'type': 'Point',
          'coordinates': [result.point.longitude, result.point.latitude],
        },
      },
  ]);

  /// Рисуемый объект [object] — на карту; null — убрать.
  Future<void> updateDraft(
    LandmarkObject? object, {
    int markerColorArgb = DisplaySettings.defaultMarkerColorArgb,
  }) async {
    if (!_attached) return;
    await _controller.setGeoJsonSource(
      draftSourceId,
      LandmarkFeatures.collection(draftFeatures(object, markerColorArgb: markerColorArgb)),
    );
  }

  /// Рисуемый маршрут, путь, набор или область: линия по точкам (у
  /// области — замкнутая, с заливкой от трёх точек; у набора линии нет) и
  /// сами точки, последняя — с `last`. Круг — заливка с контуром и центр.
  /// Точки рисуемого объекта по порядку (у области — первый контур).
  static List<LandmarkLocation> drawnPoints(LandmarkObject? object) => switch (object) {
    RouteObject(:final waypoints) || SetObject(:final waypoints) => [for (final w in waypoints) w.location],
    TrackObject(:final segments) => [for (final s in segments) ...s.locations],
    AreaObject(:final polygons) => polygons.isEmpty ? const <LandmarkLocation>[] : polygons.first.outline,
    _ => const <LandmarkLocation>[],
  };

  static List<Map<String, dynamic>> draftFeatures(
    LandmarkObject? object, {
    int markerColorArgb = DisplaySettings.defaultMarkerColorArgb,
  }) {
    if (object case CircleObject(:final center, :final radiusMeters)) {
      return draftFeatures(
        AreaObject(
          polygons: [AreaPolygon(outline: LandmarkFeatures.circleOutline(center, radiusMeters))],
          userMetadata: object.userMetadata,
        ),
        markerColorArgb: markerColorArgb,
      ).where((f) => (f['properties'] as Map)['role'] != FeatureRole.point.name).toList()..add({
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [center.longitude, center.latitude],
        },
        'properties': {'role': FeatureRole.point.name, 'last': true},
      });
    }
    final points = drawnPoints(object);
    final closed = object is AreaObject && points.length >= 3;
    final ring = [
      for (final l in points) [l.longitude, l.latitude],
    ];
    Map<String, dynamic> feature(
      Map<String, dynamic> geometry,
      FeatureRole role, [
      Map<String, dynamic> extra = const {},
    ]) => {
      'type': 'Feature',
      'geometry': geometry,
      'properties': {
        'role': role.name,
        if (object is AreaObject && object.userMetadata.style?[ShapeStyle.fillKey] != null) ...{
          'paint_color':
              '#${((object.userMetadata.colorValue ?? markerColorArgb) & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
          'fill_opacity': ShapeStyle.fromMetadata(object.userMetadata).fill == ShapeFill.solid ? 1.0 : .2,
        },
        ...extra,
      },
    };
    return [
      if (closed)
        feature({
          'type': 'Polygon',
          'coordinates': [
            [...ring, ring.first],
          ],
        }, FeatureRole.fill),
      if (points.length >= 2 && object is! SetObject)
        feature({
          'type': 'LineString',
          'coordinates': [...ring, if (closed) ring.first],
        }, FeatureRole.line),
      // У пути точек линии сотни (она чертится за прицелом) — кружками
      // только его путевые точки.
      if (object case TrackObject(:final waypoints))
        for (final w in waypoints)
          feature(
            {
              'type': 'Point',
              'coordinates': [w.location.longitude, w.location.latitude],
            },
            FeatureRole.point,
            {'last': true},
          )
      else
        for (final (i, c) in ring.indexed)
          feature({'type': 'Point', 'coordinates': c}, FeatureRole.point, {'last': i == ring.length - 1}),
    ];
  }

  /// Путь метки по нажатию: [featureId] и [layerId] из onFeatureTapped;
  /// null — нажатие не по метке.
  String? pathOf(String featureId, String layerId) {
    if (!tappableLayerIds.contains(layerId)) return null;
    final i = int.tryParse(featureId);
    return i == null || i < 0 || i >= _paths.length ? null : _paths[i];
  }

  /// Объекты для источника: у каждого id — номер в списке путей, цвет
  /// и непрозрачность, у точки со значком — `icon_image`.
  static ({List<Map<String, dynamic>> features, List<String> paths}) prepare(
    List<Map<String, dynamic>> features,
    String? Function(String fileName, String colorHex) iconImage, {
    String? photoIconImage,
    String? Function(String colorHex)? photoIconImageForColor,
    String? audioIconImage,
    int markerColorArgb = DisplaySettings.defaultMarkerColorArgb,
    bool trackTimeBounds = true,
    bool trackEvents = true,
    bool showNames = true,
    UnitSettings units = const UnitSettings(),
    AppLocalizations? labels,
    String coordinateSystem = 'wgs84',
  }) {
    final paths = <String>[];
    final out = <Map<String, dynamic>>[];
    for (final f in features) {
      final props = f['properties'] as Map<String, dynamic>;
      final role = props['role'];
      if (role == FeatureRole.label.name && props['text_default_name'] == true && !showNames) continue;
      if (role == FeatureRole.trackTime.name && !trackTimeBounds) continue;
      if (role == FeatureRole.trackEvent.name && !trackEvents) continue;
      final (color, opacity) = paintStyle(props, markerColorArgb);
      final text =
          _measurementText(props, units, labels, coordinateSystem) ?? _trackAnnotationText(props, units, labels);
      final icon = props['user_icon'] as String?;
      final customImage = icon != null && role == FeatureRole.point.name ? iconImage(icon, color) : null;
      final photoImage = props['waypoint_photo'] == true
          ? (photoIconImageForColor?.call(color) ?? photoIconImage)
          : null;
      final image = customImage ?? photoImage ?? (props['waypoint_audio'] == true ? audioIconImage : null);
      out.add({
        ...f,
        'id': '${paths.length}',
        'properties': {
          ...props,
          'paint_color': color,
          'paint_opacity': opacity,
          'icon_image': ?image,
          'text': ?text,
          if (role == FeatureRole.measurementArrow.name) 'measurement_arrow': _measurementArrowFor(color),
        },
      });
      paths.add(props['path'] as String);
    }
    return (features: out, paths: paths);
  }

  static String? _measurementText(
    Map<String, dynamic> props,
    UnitSettings units,
    AppLocalizations? labels,
    String system,
  ) {
    if (props['role'] != FeatureRole.label.name || props['measurement_mode'] == null) return null;
    if (props['measurement_mode'] == 'slope') {
      final value = props['measurement_slope'];
      return value is num
          ? formatSlope(value.toDouble(), units.slope, precision: units.shortPrecision)
          : (labels?.measurementNoElevation ?? '—');
    }
    final distance = props['measurement_distance'] as num;
    final bearing = bearingFromNorth(
      (props['measurement_bearing'] as num).toDouble(),
      (props['measurement_latitude'] as num).toDouble(),
      (props['measurement_longitude'] as num).toDouble(),
      units.northReference,
      coordinateSystem: system,
    );
    return '${formatMeasurementDistance(distance.toDouble(), units, languageCode: labels?.localeName ?? 'ru')}\n${formatBearing(bearing, units, languageCode: labels?.localeName ?? 'ru')}';
  }

  static String? _trackAnnotationText(Map<String, dynamic> props, UnitSettings units, AppLocalizations? labels) {
    if (props['role'] == FeatureRole.trackTime.name) {
      final time = DateTime.fromMillisecondsSinceEpoch(props['time'] as int);
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    if (props['role'] != FeatureRole.trackEvent.name || labels == null) return null;
    final value = props['value'] as num;
    final kind = TrackMapEvent.values.byName(props['event'] as String);
    return switch (kind) {
      TrackMapEvent.minimumElevation || TrackMapEvent.maximumElevation =>
        '${formatElevation(value.toDouble(), units, languageCode: labels.localeName)} '
            '(${kind == TrackMapEvent.minimumElevation ? labels.trackMinimum : labels.trackMaximum})',
      TrackMapEvent.maximumSpeed => '${(value * 3.6).round()} ${labels.tripSpeedUnit} (${labels.trackMaximum})',
      TrackMapEvent.pause => labels.trackPause(Duration(milliseconds: value.toInt()).inMinutes),
    };
  }

  /// Цвет объекта с учётом индивидуального цвета, категории и общей настройки.
  static (String, double) paintStyle(Map<String, dynamic> props, int markerColorArgb) {
    if (props['color'] case final String color) return (color, (props['color_opacity'] as num?)?.toDouble() ?? 1);
    if (props['role'] == FeatureRole.label.name) return (defaultLabelColor, 1);
    if (props['role'] == FeatureRole.point.name) {
      if (waypointCategoryColor(props['kind'] as String?) case final color?) return (color, 1);
      if (props['waypoint_photo'] == true) return (defaultPhotoColor, 1);
    }
    final rgb = (markerColorArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
    return ('#$rgb', (markerColorArgb >>> 24) / 255);
  }
}
