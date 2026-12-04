import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;

import '../../app/landmark_services_provider.dart';
import '../../explorer/details/landmark_geometry.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/index/landmark_index.dart';
import '../../settings/settings_model.dart';
import '../../settings/settings_service.dart';
import '../../waypoints/waypoint_dialog/coords_system.dart';
import '../map_focus.dart';
import '../coordinate_format.dart';
import '../sk42.dart';
import '../map_crosshair.dart';
import '../../theme/app_text_scaler.dart';
import '../../landmarks/on_screen/on_screen_registry.dart';
import '../../landmarks/settings/app_settings.dart';
import '../../landmarks/settings/settings_keys.dart';
import 'map_name_search.dart';
import 'map_search_format.dart';
import 'map_search_results.dart';
import 'map_tool_dialog.dart';
import 'location_projection.dart';
import 'crs_definition.dart';
import 'coordinate_format_picker.dart';

Future<void> showMapSearch(BuildContext context, WidgetRef ref, {bool byName = false}) async {
  final services = ref.read(landmarkServicesProvider);
  final mapFocus = ref.read(mapFocusProvider.notifier);
  final origin = ref.read(mapCrosshairProvider);
  final folder = ref.read(markerGroupFoldersProvider).unsorted;
  final settings = ref.read(settingsServiceProvider).value;
  final system = settings.display.coordinateSystem;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  final highlights = ref.read(mapSearchHighlightsProvider.notifier);
  final selection = await presentMapSearch(
    context,
    MapSearchDialog(
      index: services.index,
      onScreen: services.onScreen,
      settings: services.settings,
      origin: origin,
      coordinateFormat: system,
      additionalFormat: settings.display.secondaryLocationFormat,
      coordinateCrs: settings.display.coordinateCrs,
      additionalCrs: settings.display.additionalCoordinateCrs,
      system: system == 'sk42' ? CoordsSystem.sk42 : CoordsSystem.wgs84,
      byName: byName,
      findMapNames: ref.read(findMapNamesProvider),
      boundsFor: (path) async {
        final item = services.index.byPath(path);
        if (item == null) return null;
        final object = await services.geometry.objectFor(item);
        final bounds = LandmarkGeometry.boundsOf(object);
        if (bounds == null) return null;
        final (south, west, north, east) = bounds;
        return LatLngBounds(southwest: LatLng(south, west), northeast: LatLng(north, east));
      },
    ),
    units: settings.units,
  );
  if (!navigator.mounted) return;
  if (selection is LatLng) {
    highlights.show(const []);
    mapFocus.focus(selection);
  } else if (selection is MapSearchProjection && origin != null) {
    try {
      await saveLocationProjection(services, selection.value, origin, folder: folder, name: selection.name);
      if (navigator.mounted && selection.value.mode.hasDistance && selection.value.mode.hasBearing) {
        mapFocus.focus(selection.value.endpoint(origin));
      }
    } catch (_) {
      if (messenger case final state? when state.mounted) {
        state.showSnackBar(SnackBar(content: Text(labels.projectionSaveFailed)));
      }
    }
  } else if (selection is MapSearchNameHit) {
    highlights.show([selection]);
    final bounds = selection.bounds;
    if (bounds == null || bounds.southwest == bounds.northeast) {
      mapFocus.focus(selection.point);
    } else {
      mapFocus.fit(bounds);
    }
  } else if (selection is ShowMapSearchHits) {
    highlights.show(selection.hits);
    mapFocus.focus(selection.hits.first.point);
  }
}

Future<Object?> presentMapSearch(
  BuildContext context,
  MapSearchDialog dialog, {
  UnitSettings units = const UnitSettings(),
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  ModalRoute<Object>? inputRoute;
  Widget buildDialog(BuildContext context) {
    inputRoute = ModalRoute.of<Object>(context);
    return dialog;
  }

  final selection = dialog.byName
      ? await showMapToolDialog<Object>(context, builder: buildDialog)
      : await showDialog<Object>(context: context, builder: buildDialog);
  if (selection is MapSearchNameBatch) {
    await inputRoute?.completed;
    if (navigator.mounted) return showMapNameResults(navigator.context, selection, units);
  }
  return selection;
}

class MapSearchProjection {
  const MapSearchProjection(this.value, this.name);
  final LocationProjection value;
  final String name;
}

const _ink = MapToolDialog.ink, _teal = MapToolDialog.accent, _gray = Color(0xFF757575);
const _text = MapToolDialog.bodyText;

class MapSearchDialog extends StatefulWidget {
  const MapSearchDialog({
    super.key,
    required this.index,
    required this.system,
    this.byName = false,
    this.origin,
    this.coordinateFormat,
    this.additionalFormat,
    this.coordinateCrs,
    this.additionalCrs,
    this.onScreen,
    this.settings,
    this.findMapNames,
    this.boundsFor,
  });
  final LandmarkIndex index;
  final CoordsSystem system;
  final bool byName;
  final LatLng? origin;
  final String? coordinateFormat;
  final LocationFormat? additionalFormat;
  final CrsDefinition? coordinateCrs, additionalCrs;
  final OnScreenRegistry? onScreen;
  final AppSettings? settings;
  final FindMapNames? findMapNames;
  final ResolveSearchBounds? boundsFor;
  @override
  State<MapSearchDialog> createState() => _MapSearchDialogState();
}

class _MapSearchDialogState extends State<MapSearchDialog> {
  final _inputFocus = FocusNode();
  late MapSearchFormat _mode;
  MapSearchFormat? _extra;
  CrsDefinition? _customCrs;
  final _a = TextEditingController(), _b = TextEditingController(), _combined = TextEditingController();
  final _name = TextEditingController(), _code = TextEditingController();
  final _distance = TextEditingController(), _bearing = TextEditingController();
  String _hintA = '', _hintB = '', _hintCode = '';
  String _hint(TextEditingController c) => identical(c, _a)
      ? _hintA
      : identical(c, _b)
      ? _hintB
      : identical(c, _code)
      ? _hintCode
      : identical(c, _distance)
      ? '100'
      : identical(c, _bearing)
      ? '0'
      : '';
  String _value(TextEditingController c) => c.text.isEmpty ? _hint(c) : c.text;
  var _unit = ProjectionDistanceUnit.meters;
  bool _single = false, _error = false, _south = false, _west = false;
  bool _combinedInitialized = false;
  bool _mapNamesBusy = false;
  int _mapNameRequest = 0;
  AppLocalizations get t => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  static bool _primary(MapSearchFormat m) =>
      m == MapSearchFormat.name || m == MapSearchFormat.wgs84 || m == MapSearchFormat.sk42;
  bool get _coded => _mode.coded;
  String get _pair => (_mode == MapSearchFormat.sk42 || _mode == MapSearchFormat.customGrid)
      ? 'X = ${_value(_a)}  Y = ${_value(_b)}'
      : "${_value(_a).replaceAll(',', '.')}${_mode == MapSearchFormat.wgs84 ? '°' : ''} ${_south ? 'S' : 'N'} ${_value(_b).replaceAll(',', '.')}${_mode == MapSearchFormat.wgs84 ? '°' : ''} ${_west ? 'W' : 'E'}";
  String get _projectionText => [
    if (_mode.projection!.hasDistance) '${_value(_distance)} ${_unit.label(t.localeName)}',
    if (_mode.projection!.hasBearing) '${_value(_bearing)}°',
  ].join(' / ');
  static String _number(double value) => value.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  void initState() {
    super.initState();
    _inputFocus.addListener(_scheduleInputVisible);
    _customCrs = widget.coordinateCrs;
    _mode = widget.coordinateCrs != null
        ? MapSearchFormat.customGrid
        : MapSearchFormat.fromLocationFormat(LocationFormat.parse(widget.coordinateFormat)) ??
              (widget.system == CoordsSystem.sk42 ? MapSearchFormat.sk42 : MapSearchFormat.wgs84);
    final defaultMode = _mode;
    try {
      final raw = widget.settings?.getString(SettingsKeys.mapSearchForm);
      final saved = raw == null ? null : jsonDecode(raw);
      if (saved is Map<String, dynamic>) {
        final mode = saved['mode'] == 'mapObjects' ? 'name' : saved['mode'];
        _mode = MapSearchFormat.values.where((m) => m.name == mode).firstOrNull ?? _mode;
        _extra = MapSearchFormat.values.where((m) => m.name == saved['format'] && !_primary(m)).firstOrNull;
        _single = saved['single'] == true;
        _unit = ProjectionDistanceUnit.values.where((u) => u.name == saved['unit']).firstOrNull ?? _unit;
        if (saved['crs'] is Map) {
          _customCrs = CrsDefinition.fromJson(Map<String, dynamic>.from(saved['crs']))..validate();
        }
        if (saved['name'] is String) _name.text = saved['name'];
        if (saved['distance'] is String) _distance.text = saved['distance'];
        if (saved['bearing'] is String) _bearing.text = saved['bearing'];
      }
    } catch (_) {
      // Ignore damaged UI preferences and use the coordinate-system default.
    }
    if (_customCrs == null) {
      if (_mode == MapSearchFormat.customGrid) _mode = defaultMode;
      if (_extra == MapSearchFormat.customGrid) _extra = null;
    }
    final additional = MapSearchFormat.fromLocationFormat(widget.additionalFormat);
    if (widget.additionalCrs != null && _extra != MapSearchFormat.customGrid) {
      _customCrs = widget.additionalCrs;
      _mode = MapSearchFormat.customGrid;
      _extra = _mode;
    } else if (additional != null && _extra != MapSearchFormat.customGrid) {
      _mode = additional;
      _extra = additional;
    }
    if (!_primary(_mode)) _extra = _mode;
    if (widget.byName) _mode = MapSearchFormat.name;
    _seed(widget.origin);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_combinedInitialized) return;
    _combinedInitialized = true;
    if (_single && !_mode.byName) {
      _combined.text = _mode.projection != null
          ? _projectionText
          : _coded
          ? _value(_code)
          : _pair;
    }
  }

  void _persist() {
    widget.settings
        ?.setString(
          SettingsKeys.mapSearchForm,
          jsonEncode({
            'mode': _mode.name,
            'format': _extra?.name,
            if (_customCrs != null) 'crs': _customCrs!.toJson(),
            'single': _single,
            'unit': _unit.name,
            'name': _name.text,
            'distance': _distance.text,
            'bearing': _bearing.text,
          }),
        )
        .catchError((_) {});
  }

  void _scheduleInputVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureInputVisible());
  }

  void _ensureInputVisible() {
    if (mounted) MapToolDialog.revealFocusedInput(_inputFocus);
  }

  void _seed(LatLng? point) {
    _a.clear();
    _b.clear();
    _code.clear();
    _hintA = '';
    _hintB = '';
    _hintCode = '';
    if (point == null) {
      _a.clear();
      _b.clear();
      _code.clear();
      return;
    }
    _south = point.latitude < 0;
    _west = point.longitude < 0;
    if (_mode == MapSearchFormat.customGrid) {
      final p = _customCrs?.project(point.latitude, point.longitude);
      if (p != null) {
        _hintA = _customCrs!.formatValue(p.first);
        _hintB = _customCrs!.formatValue(p.second);
      }
    } else if (_mode == MapSearchFormat.sk42) {
      final p = toSk42(point.latitude, point.longitude);
      _hintA = p.x.round().toString();
      _hintB = p.y.round().toString();
    } else if (_mode == MapSearchFormat.wgs84) {
      _hintA = point.latitude.abs().toStringAsFixed(6);
      _hintB = point.longitude.abs().toStringAsFixed(6);
    } else if (_coded) {
      _hintCode = formatMapCoordinates(point.latitude, point.longitude, _mode.coordinateId);
    } else if (_mode == MapSearchFormat.degreesMinutes || _mode == MapSearchFormat.degreesMinutesSeconds) {
      final lines = formatCoordinateLines(
        formatMapCoordinates(point.latitude, point.longitude, _mode.coordinateId),
        _mode.coordinateId,
      );
      _hintA = lines.first.replaceAll(RegExp(r'\s*[NS]$'), '');
      _hintB = lines.last.replaceAll(RegExp(r'\s*[EW]$'), '');
    }
  }

  @override
  void dispose() {
    _persist();
    _inputFocus.dispose();
    for (final c in [_a, _b, _combined, _name, _code, _distance, _bearing]) {
      c.dispose();
    }
    super.dispose();
  }

  LatLng? _point() {
    final text = _single
        ? _combined.text
        : _coded
        ? _value(_code)
        : _pair;
    if (_mode == MapSearchFormat.customGrid) {
      final point = _customCrs?.parse(text);
      return point == null ? null : LatLng(point.latitude, point.longitude);
    }
    return parseMapSearchFormat(text, _mode);
  }

  void _changeMode(MapSearchFormat mode, {CrsDefinition? crs}) {
    if (mode == _mode && (crs == null || crs.id == _customCrs?.id)) return;
    final point = !_mode.byName && _mode.projection == null ? _point() : null;
    setState(() {
      if (crs != null) _customCrs = crs;
      _mode = mode;
      if (!widget.byName && !_primary(mode)) _extra = mode;
      _error = false;
      _clearMapNames();
      _seed(point ?? widget.origin);
      if (_single && !_mode.byName) {
        _combined.text = _mode.projection != null
            ? _projectionText
            : _coded
            ? _value(_code)
            : _pair;
      }
    });
    _persist();
    _scheduleInputVisible();
  }

  void _toggleSingle(bool value) {
    if (value == _single) return;
    if (value) {
      _combined.text = _mode.projection != null
          ? _projectionText
          : _coded
          ? _value(_code)
          : _pair;
    } else if (_mode.projection case final mode?) {
      final p = parseProjectionText(_combined.text, mode, _unit);
      if (p == null) {
        setState(() => _error = true);
        return;
      }
      _distance.text = _number(p.distanceMeters / _unit.factor);
      _bearing.text = _number(p.bearingDegrees);
    } else {
      final point = _point();
      if (point == null) {
        setState(() => _error = true);
        return;
      }
      _seed(point);
    }
    setState(() {
      _single = value;
      _error = false;
    });
    _persist();
    _scheduleInputVisible();
  }

  void _locate() {
    if (_mode.byName) {
      _persist();
      _searchNames();
      return;
    }
    if (_mode.projection case final mode?) {
      final p = _single
          ? parseProjectionText(_combined.text, mode, _unit)
          : LocationProjection(
              mode: mode,
              distanceMeters: (projectionNumber(_value(_distance)) ?? double.nan) * _unit.factor,
              bearingDegrees: projectionNumber(_value(_bearing)) ?? double.nan,
            );
      if (p == null || !p.valid || widget.origin == null) {
        setState(() => _error = true);
      } else {
        _distance.text = _number(p.distanceMeters / _unit.factor);
        _bearing.text = _number(p.bearingDegrees);
        final name = [
          if (mode.hasDistance) '${_number(p.distanceMeters / _unit.factor)} ${_unit.label(t.localeName)}',
          if (mode.hasBearing) '${_number(p.bearingDegrees)}°',
          if (mode.reversed) '(${t.projectionReverseBearing})',
        ].join(' / ');
        Navigator.pop(context, MapSearchProjection(p, name));
      }
    } else {
      final point = _point();
      if (point == null) {
        setState(() => _error = true);
      } else {
        Navigator.pop(context, point);
      }
    }
  }

  void _clearMapNames() {
    _mapNameRequest++;
    _mapNamesBusy = false;
  }

  Future<void> _searchNames() async {
    final query = _name.text.trim();
    final onScreen = _mode == MapSearchFormat.onScreen;
    if ((query.isEmpty && !onScreen) || _mapNamesBusy) return;
    final request = ++_mapNameRequest;
    setState(() => _mapNamesBusy = true);
    final t = this.t;
    final origin = widget.origin;
    final local = _searchLandmarks(normalizedMapName(query), onScreen);
    final find = widget.findMapNames;
    MapNameSearchResult? maps;
    if (!onScreen && find != null && query.isNotEmpty) {
      try {
        maps = await find(query);
      } on Exception {
        maps = const MapNameSearchResult(searched: false);
      }
    }
    final hits = [
      ...await local,
      for (final match in maps?.matches ?? const <MapNameMatch>[])
        MapSearchNameHit(
          name: match.label,
          point: match.point,
          exact: match.exact,
          source: [
            if (match.street) t.mapSearchStreet else if (match.settlement) t.mapSearchSettlement,
            if (match.nearbyPlace case final place?) t.mapSearchNearPlace(place),
            match.source,
          ].join(' · '),
        ),
    ];
    if (!mounted || request != _mapNameRequest) return;
    setState(() => _mapNamesBusy = false);
    _inputFocus.unfocus();
    Navigator.pop(
      context,
      MapSearchNameBatch(query: query, origin: origin, hits: hits, mapUnavailable: maps?.searched == false),
    );
  }

  Future<List<MapSearchNameHit>> _searchLandmarks(String query, bool onScreen) async {
    final matches = widget.index.items
        .where((item) {
          return normalizedMapName(item.name).contains(query) &&
              (!onScreen ||
                  (widget.onScreen?.isVisible(item.filePath) ?? true) &&
                      (widget.onScreen?.isVisible(item.path) ?? true));
        })
        .toList(growable: false);
    final label = onScreen ? t.mapSearchOnScreen : t.mapSearchLandmarks;
    final hits = <MapSearchNameHit>[];
    for (final item in matches) {
      LatLng? point;
      LatLngBounds? bounds;
      if (item.latitude case final lat? when item.longitude != null) {
        point = LatLng(lat, item.longitude!);
      } else {
        try {
          bounds = await widget.boundsFor?.call(item.path);
        } on Exception {
          continue;
        }
        if (bounds != null) {
          point = LatLng(
            (bounds.southwest.latitude + bounds.northeast.latitude) / 2,
            (bounds.southwest.longitude + bounds.northeast.longitude) / 2,
          );
        }
      }
      if (point != null) hits.add(MapSearchNameHit(name: item.name, point: point, bounds: bounds, source: label));
    }
    return hits;
  }

  InputDecoration _decoration({String? prefix, String? suffix}) => InputDecoration(
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    prefixText: prefix,
    suffixText: suffix,
    prefixStyle: _text.copyWith(color: _gray),
    suffixStyle: _text.copyWith(color: _gray),
    border: const UnderlineInputBorder(borderRadius: BorderRadius.zero),
    enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF9E9E9E))),
    focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _teal, width: 2)),
  );
  Widget _input(String key, TextEditingController c, {String? prefix, String? suffix, bool text = false}) => TextField(
    key: Key(key),
    controller: c,
    focusNode:
        identical(c, _a) ||
            identical(c, _combined) ||
            identical(c, _code) ||
            identical(c, _distance) ||
            identical(c, _bearing) && !_mode.projection!.hasDistance
        ? _inputFocus
        : null,
    style: _text.copyWith(fontSize: 18 / AppTextScaler.factor, letterSpacing: .1, height: 1.33),
    autofocus:
        identical(c, _a) ||
        identical(c, _combined) ||
        identical(c, _code) ||
        identical(c, _distance) ||
        identical(c, _bearing) && !_mode.projection!.hasDistance,
    cursorColor: _teal,
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: text ? TextInputType.text : const TextInputType.numberWithOptions(decimal: true, signed: true),
    textInputAction: TextInputAction.done,
    onSubmitted: (_) => _locate(),
    onChanged: (_) => setState(() => _error = false),
    decoration: _decoration(prefix: prefix, suffix: suffix).copyWith(
      hintText: _hint(c),
      hintStyle: _text.copyWith(
        fontSize: 18 / AppTextScaler.factor,
        letterSpacing: .1,
        height: 1.33,
        color: const Color(0xFF9E9E9E),
        fontStyle: FontStyle.italic,
      ),
    ),
  );
  Widget _radio(MapSearchFormat value) => SizedBox(
    width: 32,
    child: Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Radio<MapSearchFormat>(
        value: value,
        activeColor: _ink,
        fillColor: const WidgetStatePropertyAll(_ink),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    ),
  );
  Widget _criterion(MapSearchFormat mode) => InkWell(
    key: Key('map_search_mode_${mode.name}'),
    onTap: () => _changeMode(mode),
    child: SizedBox(
      height: 40,
      child: Row(
        children: [
          _radio(mode),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 8, top: 2.4),
              child: Text(mode.label(t), style: _text),
            ),
          ),
        ],
      ),
    ),
  );
  Widget _grayButton(String label, VoidCallback onTap, {Key? key}) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xFFD6D7D7),
          borderRadius: BorderRadius.all(Radius.circular(1)),
          boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 1, offset: Offset(0, 1))],
        ),
        child: Center(child: Text(label, style: _text)),
      ),
    ),
  );
  Widget _hemisphere(bool latitude) => Padding(
    padding: const EdgeInsets.only(left: 5.6),
    child: SizedBox(
      width: 48,
      height: 48,
      child: _grayButton(
        latitude ? (_south ? 'S' : 'N') : (_west ? 'W' : 'E'),
        () => setState(() {
          if (latitude) {
            _south = !_south;
          } else {
            _west = !_west;
          }
          _error = false;
        }),
        key: Key(latitude ? 'map_search_latitude_hemisphere' : 'map_search_longitude_hemisphere'),
      ),
    ),
  );
  Widget _clearButton(TextEditingController c) => SizedBox(
    width: 36,
    height: 44,
    child: IconButton(
      tooltip: t.mapSearchClear,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      onPressed: () => setState(() {
        c.clear();
        if (identical(c, _name)) _clearMapNames();
        _error = false;
      }),
      icon: const Icon(Icons.close, size: 20, color: _ink),
    ),
  );
  Widget _clearableInput(String key, TextEditingController c) => Row(
    children: [
      Expanded(child: _input(key, c, text: true)),
      _clearButton(c),
    ],
  );
  Widget _degree() => SizedBox(
    width: 8.8,
    child: Text(
      '°',
      textAlign: TextAlign.center,
      style: _text.copyWith(fontSize: 18 / AppTextScaler.factor, color: const Color(0xFF9E9E9E), letterSpacing: 0),
    ),
  );
  Widget _coordinateRow(bool first) => SizedBox(
    height: (_mode == MapSearchFormat.sk42 || _mode == MapSearchFormat.customGrid) ? 44 : 48,
    child: Row(
      children: [
        if ((_mode == MapSearchFormat.sk42 || _mode == MapSearchFormat.customGrid))
          SizedBox(
            width: 38.8,
            child: Text(
              first ? 'X = ' : 'Y = ',
              style: _text.copyWith(fontSize: 18 / AppTextScaler.factor, color: _gray, letterSpacing: 0),
            ),
          ),
        Expanded(
          child: _input(
            first ? 'map_search_first' : 'map_search_second',
            first ? _a : _b,
            text:
                (_mode != MapSearchFormat.sk42 && _mode != MapSearchFormat.customGrid) &&
                _mode != MapSearchFormat.wgs84,
          ),
        ),
        if (_mode == MapSearchFormat.wgs84) _degree(),
        if ((_mode != MapSearchFormat.sk42 && _mode != MapSearchFormat.customGrid)) _hemisphere(first),
      ],
    ),
  );
  Future<void> _pickFormat() async {
    final selected = await showDialog<CoordinateFormatSelection>(
      context: context,
      builder: (_) => CoordinateFormatPicker(
        selected: _mode,
        selectedCrs: _mode == MapSearchFormat.customGrid ? _customCrs : null,
        settings: widget.settings,
      ),
    );
    if (!mounted || selected == null) return;
    if (selected.crs case final crs?) {
      _changeMode(MapSearchFormat.customGrid, crs: crs);
    } else if (selected.mode case final mode?) {
      _changeMode(mode);
    }
  }

  @override
  Widget build(BuildContext context) => MapToolDialog(
    key: const Key('map_search_dialog'),
    onLayout: _ensureInputVisible,
    title: Row(
      children: [
        const Icon(Icons.search, color: _ink, size: 24),
        const SizedBox(width: 16),
        Flexible(child: Text(t.mapToolSearch)),
      ],
    ),
    actions: [
      MapToolDialog.action(t.cancel.toUpperCase(), () => Navigator.pop(context)),
      MapToolDialog.action(t.mapSearchSubmit.toUpperCase(), _locate, key: const Key('map_search_go')),
    ],
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 21.6,
          child: Text(t.projectionCriteria, style: _text.copyWith(color: _teal)),
        ),
        RadioGroup<MapSearchFormat>(
          groupValue: _mode,
          onChanged: (v) {
            if (v != null) _changeMode(v);
          },
          child: Column(
            children: [
              _criterion(MapSearchFormat.name),
              if (widget.byName)
                _criterion(MapSearchFormat.onScreen)
              else ...[
                _criterion(MapSearchFormat.wgs84),
                _criterion(MapSearchFormat.sk42),
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      const SizedBox(width: 32),
                      Expanded(
                        child: _grayButton(
                          (_extra == MapSearchFormat.customGrid
                                  ? _customCrs?.name ?? t.formatLocation
                                  : _extra?.label(t) ?? t.formatLocation)
                              .toUpperCase(),
                          _pickFormat,
                          key: const Key('map_search_format_picker'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (_mode.byName) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('map_search_name'),
                  controller: _name,
                  focusNode: _inputFocus,
                  autofocus: true,
                  style: _text.copyWith(fontSize: 18 / AppTextScaler.factor, letterSpacing: .1, height: 1.33),
                  onChanged: (_) => setState(_clearMapNames),
                  onSubmitted: (_) => _locate(),
                  textInputAction: TextInputAction.search,
                  decoration: _decoration(),
                ),
              ),
              _clearButton(_name),
            ],
          ),
          if (_mapNamesBusy) const LinearProgressIndicator(),
        ] else ...[
          if (_single)
            _clearableInput('map_search_coordinates', _combined)
          else if (_coded)
            _clearableInput('map_search_code', _code)
          else if (_mode.projection case final mode?) ...[
            if (mode.hasDistance)
              Row(
                children: [
                  Expanded(child: _input('map_search_distance', _distance)),
                  const SizedBox(width: 8),
                  DropdownButton<ProjectionDistanceUnit>(
                    key: const Key('map_search_distance_unit'),
                    value: _unit,
                    style: _text,
                    items: [
                      for (final unit in ProjectionDistanceUnit.values)
                        DropdownMenuItem(value: unit, child: Text(unit.label(t.localeName))),
                    ],
                    onChanged: (unit) {
                      if (unit == null) return;
                      setState(() {
                        final value = projectionNumber(_value(_distance));
                        if (value != null && value.isFinite) {
                          _distance.text = _number(value * _unit.factor / unit.factor);
                        }
                        _unit = unit;
                      });
                    },
                  ),
                ],
              ),
            if (mode.hasBearing)
              Row(
                children: [
                  Expanded(child: _input('map_search_bearing', _bearing)),
                  _degree(),
                ],
              ),
          ] else ...[
            _coordinateRow(true),
            _coordinateRow(false),
          ],
          const SizedBox(height: 16),
          InkWell(
            key: const Key('map_search_single'),
            onTap: () => _toggleSingle(!_single),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    height: 24,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Checkbox(
                        value: _single,
                        activeColor: _teal,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => _toggleSingle(v ?? false),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8, top: 2.4),
                      child: Text(t.projectionSingleField, style: _text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (_error)
          Text(
            _mode.projection == null ? t.mapSearchInvalid : t.projectionInvalid,
            key: const Key('map_search_error'),
            style: _text.copyWith(color: Colors.red.shade700),
          ),
      ],
    ),
  );
}
