import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../menu/menu_widgets.dart';
import '../waypoints/waypoint_color.dart';
import '../waypoints/waypoint_color_picker.dart';
import '../widgets/quick_entrance.dart';
import 'grid_style_preview.dart';
import 'menu_appearance_preview.dart';
import 'settings_model.dart';
import 'settings_service.dart';
import 'target_line_style_bridge.dart';
import 'zoom_controls_preview.dart';

class SettingsOverlayController extends Notifier<bool> {
  @override
  bool build() => false;
  void open() => state = true;
  void close() => state = false;
}

final settingsOverlayProvider = NotifierProvider<SettingsOverlayController, bool>(SettingsOverlayController.new);

class SettingsQuickEditor extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? key) => state = key;
}

final settingsQuickEditorProvider = NotifierProvider<SettingsQuickEditor, String?>(SettingsQuickEditor.new);

/// Bottom alignment takes precedence when a target falls behind the panel.
Rect settingsPanelBounds(Size size, EdgeInsets padding, Offset? target) {
  final tablet = size.width >= 600;
  final margin = tablet ? 16.0 : 8.0;
  final left = padding.left + margin;
  final rightLimit = size.width - padding.right - margin;
  final availableWidth = (rightLimit - left).clamp(0.0, size.width);
  final width = tablet ? (size.width / 2 - left - 12).clamp(0.0, 400.0) : availableWidth;
  final safeTop = padding.top + margin;
  final safeBottom = size.height - padding.bottom - margin;
  final availableHeight = (safeBottom - safeTop).clamp(0.0, size.height);
  final desiredHeight = size.height * (tablet ? .75 : .52);
  final bottomLimit = tablet ? availableHeight : (safeBottom - size.height / 2 - 12).clamp(0.0, availableHeight);
  final height = desiredHeight.clamp(0.0, bottomLimit);
  return Rect.fromLTWH(left, safeBottom - height, width, height);
}

/// Compact settings panel positioned over the map by its parent.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    this.onClose,
    this.mobile = false,
    this.onEditorBackChanged,
    this.initialEditor,
    this.quickOptions = false,
    this.editorOnly = false,
  });
  final VoidCallback? onClose;
  final bool mobile;
  final ValueChanged<VoidCallback?>? onEditorBackChanged;
  final String? initialEditor;
  final bool quickOptions;
  final bool editorOnly;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _search = TextEditingController();
  String? _editing;
  HSVColor _statusColorDraft = HSVColor.fromColor(Colors.white);
  bool _searchOpen = false;
  final Set<String> _expandedCoordinateGroups = {};
  Timer? _sliderTimer;
  double? _pendingSlider;
  double? _sliderDraft;
  SettingsConfig Function(SettingsConfig, double)? _sliderApply;

  AppLocalizations get t => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  @override
  void initState() {
    super.initState();
    _editing = widget.initialEditor;
    _resetCoordinateGroups(_editing);
  }

  @override
  void dispose() {
    widget.onEditorBackChanged?.call(null);
    _flushSlider();
    _search.dispose();
    super.dispose();
  }

  Future<void> _chooseMapColor({
    required String title,
    required Color initial,
    required SettingsConfig Function(SettingsConfig, WaypointColorPick) apply,
  }) async {
    final pick = await showMapColorPicker(context, initial: initial, title: title, labels: t);
    if (mounted && pick != null) await _change((settings) => apply(settings, pick));
  }

  Future<void> _chooseTrackStyle(DisplaySettings display) async {
    var bounds = display.trackTimeBounds;
    var events = display.trackEvents;
    final labels = t;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDraft) => AlertDialog(
          key: const Key('track_style_dialog'),
          constraints: const BoxConstraints(maxWidth: 548),
          title: Text(labels.trackStyle),
          contentPadding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          content: SizedBox(
            width: 500,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(labels.trackTimeBounds),
                  value: bounds,
                  onChanged: (value) => setDraft(() => bounds = value!),
                ),
                CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(labels.trackShowEvents),
                  value: events,
                  onChanged: (value) => setDraft(() => events = value!),
                ),
              ],
            ),
          ),
          scrollable: true,
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(labels.okAction)),
          ],
        ),
      ),
    );
    if (mounted && confirmed == true && (bounds != display.trackTimeBounds || events != display.trackEvents)) {
      await _change(
        (s) => s.copyWith(display: s.display.copyWith(trackTimeBounds: bounds, trackEvents: events)),
        key: 'track_style',
      );
    }
  }

  Future<void> _change(SettingsConfig Function(SettingsConfig) update, {String? key}) async {
    final optionKey = key ?? _editing;
    String? selectedCoordinateSystem;
    try {
      final service = ref.read(settingsServiceProvider);
      await service.update((current) {
        final next = update(current);
        selectedCoordinateSystem = next.display.coordinateSystem;
        return next;
      });
      if (optionKey == 'coordinate_system') {
        await service.rememberQuickOption(
          'coordinate_${selectedCoordinateSystem!}',
        );
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.settingsError)));
    }
  }

  void _flushSlider() {
    _sliderTimer?.cancel();
    _sliderTimer = null;
    final value = _pendingSlider;
    final apply = _sliderApply;
    _pendingSlider = null;
    if (value != null && apply != null) unawaited(_change((s) => apply(s, value)));
  }

  void _slide(double value, SettingsConfig Function(SettingsConfig, double) apply) {
    setState(() {
      _pendingSlider = value;
      _sliderDraft = value;
      _sliderApply = apply;
    });
    _sliderTimer ??= Timer(const Duration(milliseconds: 70), _flushSlider);
  }

  Future<void> _export() async {
    try {
      final json = await ref.read(settingsServiceProvider).exportJson();
      final result = await FilePicker.saveFile(
        dialogTitle: t.export,
        fileName: 'sabyrmap-settings.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(json)),
      );
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(result == null ? t.exportCancelled : t.exported)));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.settingsError)));
    }
  }

  void _resetCoordinateGroups(String? key) {
    _expandedCoordinateGroups.clear();
    final display = ref.read(settingsServiceProvider).value.display;
    final selected = key == 'coordinate_system'
        ? display.coordinateSystem
        : key == 'additional_location'
        ? display.additionalCoordinateSystem
        : null;
    if (selected == 'sk42' || (selected?.startsWith('pulkovo42_') ?? false)) {
      _expandedCoordinateGroups.add('russia');
    } else if (const {
      'maidenhead',
      'geohash',
      'geo_uri',
      'world_mercator',
      'pseudo_mercator',
      'open_location_code',
    }.contains(selected)) {
      _expandedCoordinateGroups.add('world');
    }
  }

  void _edit(String key) {
    _resetCoordinateGroups(key);
    _flushSlider();
    widget.onEditorBackChanged?.call(_back);
    setState(() {
      _editing = key;
      _sliderDraft = null;
      if (key == 'panel_status_color') {
        final display = ref.read(settingsServiceProvider).value.display;
        _statusColorDraft = HSVColor.fromColor(Color(display.statusPanelArgb));
      }
    });
  }

  void _back() {
    _flushSlider();
    if (widget.editorOnly && _editing != 'panel_status_color') {
      widget.onClose?.call();
      return;
    }
    if (_editing == 'panel_status_color') {
      setState(() => _editing = 'panel_status_style');
      return;
    }
    widget.onEditorBackChanged?.call(null);
    setState(() {
      _editing = null;
      _sliderDraft = null;
    });
  }

  void _openQuickEditor(String key) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (dialogContext, _, __) =>
          SettingsScreen(initialEditor: key, editorOnly: true, onClose: () => Navigator.of(dialogContext).pop()),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(settingsServiceProvider);
    ref.watch(targetLineStyleBridgeProvider);
    if (widget.quickOptions) {
      return ListenableBuilder(
        listenable: service,
        builder: (context, _) {
          final quickOptions = service.quickOptions.toList();
          final coordinateOptions = <String>{
            if (service.value.display.coordinateSystem != const DisplaySettings().coordinateSystem ||
                quickOptions.any((key) => key.startsWith('coordinate_')))
              service.value.display.coordinateSystem,
          };
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final coordinate in coordinateOptions)
                if (_coordinateOptions().where((choice) => choice.value == coordinate).firstOrNull case final choice?)
                  ReferenceCheckboxItem(
                    key: Key('quick_option_coordinate_$coordinate'),
                    label: '${t.coordinateGrid}: ${choice.label}',
                    subtitle: choice.subtitle,
                    onSettings: () => _openQuickEditor('coordinate_system'),
                    value: service.value.display.coordinateGridVisible,
                    onChanged: (enabled) => unawaited(
                      _change(
                        (s) => s.copyWith(display: s.display.copyWith(coordinateGridVisible: enabled)),
                        key: 'coordinate_grid_enabled',
                      ),
                    ),
                  ),
              if (service.value.display.additionalCoordinateSystem != 'none')
                if (_coordinateOptions(
                      additional: true,
                    ).where((choice) => choice.value == service.value.display.additionalCoordinateSystem).firstOrNull
                    case final choice?)
                  ReferenceCheckboxItem(
                    key: const Key('quick_option_additional_location'),
                    label: '${t.coordinateGrid}: ${choice.label}',
                    subtitle: choice.subtitle,
                    onSettings: () => _openQuickEditor('additional_location'),
                    value: service.value.display.secondaryCoordinateGridVisible,
                    onChanged: (enabled) => unawaited(
                      _change(
                        (s) => s.copyWith(display: s.display.copyWith(secondaryCoordinateGridVisible: enabled)),
                        key: 'secondary_coordinate_grid_visible',
                      ),
                    ),
                  ),
            ],
          );
        },
      );
    }
    if (widget.editorOnly) {
      return SafeArea(
        child: Center(
          child: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              width: (_editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference')
                  ? (constraints.maxWidth * .86).clamp(0.0, 548.0)
                  : _isCoordinateEditor
                  ? (constraints.maxWidth * .86).clamp(0.0, 560.0)
                  : (constraints.maxWidth - 32).clamp(0.0, 560.0),
              height: (_editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference')
                  ? (constraints.maxHeight * .92).clamp(0.0, _editing == 'bearing_unit' ? 552.0 : ((_editing == 'pressure' || _editing == 'north_reference') ? 264.0 : 448.0))
                  : _isCoordinateEditor
                  ? constraints.maxHeight * .94
                  : (constraints.maxHeight * .84).clamp(0.0, 650.0),
              child: Material(
                key: const Key('quick_settings_dialog'),
                color: Colors.white,
                elevation: 8,
                borderRadius: BorderRadius.circular(4),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: ThemeData.light(
                    useMaterial3: true,
                  ).copyWith(colorScheme: const ColorScheme.light(primary: Color(0xFF00897B))),
                  child: ListenableBuilder(
                    listenable: service,
                    builder: (context, _) {
                      final rows = _rows(service.value, service);
                      final title =
                          rows.where((row) => row.key == _editing).map((row) => row.title).firstOrNull ??
                          t.settingsTitle;
                      return Column(
                        children: [
                          SizedBox(
                            height: 56,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 20),
                                    child: Text(
                                      title,
                                      style: TextStyle(
                                        fontSize: (_editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference') ? 20 : 18,
                                        fontWeight: (_editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference') ? FontWeight.normal : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_editing != 'format_area' && _editing != 'bearing_unit' && _editing != 'slope' && _editing != 'pressure' && _editing != 'north_reference')
                                  IconButton(tooltip: t.close, onPressed: widget.onClose, icon: const Icon(Icons.close)),
                              ],
                            ),
                          ),
                          Expanded(child: _editor(service.value, rows)),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Theme(
      data: ThemeData.light(useMaterial3: true).copyWith(
        colorScheme: const ColorScheme.light(primary: Color(0xFF00897B)),
        dividerColor: const Color(0xFFE0E0E0),
      ),
      child: Material(
        key: const Key('settings_overlay'),
        color: Colors.white,
        elevation: widget.mobile ? 0 : 8,
        shape: widget.mobile
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: const BorderSide(color: Color(0xFFDDDDDD)),
              ),
        clipBehavior: Clip.antiAlias,
        child: ListenableBuilder(
          listenable: service,
          builder: (context, _) {
            final c = service.value;
            final allRows = _rows(c, service);
            final rows = [
              for (final group in [
                t.unitsTab,
                t.generalSection,
                t.mapSection,
                t.markersSection,
                t.locationSection,
                t.trackSection,
                t.orientationSection,
                t.lineSection,
                t.labelSection,
                t.displayTab,
                t.advancedTab,
              ])
                ...allRows.where((row) => row.group == group),
            ];
            final rawQuery = _search.text.trim().toLowerCase();
            final query = rawQuery.contains('.') ? rawQuery.split('.').last : rawQuery;
            final matching = rows
                .where(
                  (r) =>
                      query.isEmpty ||
                      '${r.title} ${r.key} ${r.value} ${(r.key == 'coordinate_system' || r.key == 'additional_location') ? t.locationSearchKeywords : ''}'
                          .toLowerCase()
                          .contains(query),
                )
                .toList();
            final content = Column(
              children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      if (_editing != null && !widget.mobile)
                        IconButton(
                          key: const Key('settings_back'),
                          onPressed: _back,
                          icon: const Icon(Icons.arrow_back, size: 20),
                        ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text(
                            _editing == null || widget.mobile
                                ? t.settingsTitle
                                : _editing == 'panel_status_color'
                                ? t.colorLabel
                                : rows.where((r) => r.key == _editing).map((r) => r.title).firstOrNull ??
                                      t.settingsTitle,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_editing == null || widget.mobile)
                        IconButton(
                          key: const Key('settings_search_toggle'),
                          tooltip: t.search,
                          onPressed: () => setState(() {
                            _searchOpen = !_searchOpen;
                            if (!_searchOpen) _search.clear();
                          }),
                          icon: const Icon(Icons.search, size: 20),
                        ),
                      IconButton(
                        key: const Key('settings_close'),
                        tooltip: t.close,
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE0E0E0)),
                if ((_editing == null || widget.mobile) && _searchOpen)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: TextField(
                      key: const Key('settings_search'),
                      controller: _search,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: t.search,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(vertical: 7),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                Expanded(
                  child: _editing == null || widget.mobile
                      ? ListView(
                          key: const Key('settings_list'),
                          padding: EdgeInsets.zero,
                          children: [
                            if (matching.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(t.noResults)),
                            for (var i = 0; i < matching.length; i++) ...[
                              if (i == 0 || matching[i - 1].group != matching[i].group) _heading(matching[i].group),
                              matching[i].child,
                            ],
                          ],
                        )
                      : _editor(c, rows),
                ),
              ],
            );
            if (!widget.mobile) return content;
            final title = _editing == 'panel_status_color'
                ? t.colorLabel
                : rows.where((row) => row.key == _editing).map((row) => row.title).firstOrNull ?? t.settingsTitle;
            return SafeArea(
              child: Stack(
                children: [
                  content,
                  if (_editing != null) ...[
                    Positioned.fill(
                      child: ModalBarrier(
                        key: const Key('settings_mobile_barrier'),
                        color: Colors.black54,
                        dismissible: true,
                        onDismiss: _back,
                      ),
                    ),
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final long =
                              _editing == 'coordinate_system' ||
                              _editing == 'additional_location' ||
                              _editing == 'distance_unit' ||
                              _editing == 'bearing_unit';
                          final medium = _editing == 'format_area' || _editing == 'slope';
                          final factor = long
                              ? .84
                              : medium
                              ? .70
                              : .45;
                          final width = _isStatusEditor || _isMenuAppearanceEditor || _isZoomControlsEditor || _isGridStyleEditor || _isLongPressEditor
                              ? (constraints.maxWidth - 32).clamp(0.0, 548.0)
                              : _isDetailLevelEditor || _editing == 'distance_unit' || _editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference'
                              ? (constraints.maxWidth * .86).clamp(0.0, 548.0)
                              : _isCoordinateEditor
                              ? (constraints.maxWidth * .86).clamp(0.0, 560.0)
                              : (constraints.maxWidth - 32).clamp(0.0, 520.0);
                          final height = _isDetailLevelEditor
                              ? (constraints.maxHeight * .96).clamp(0.0, 352.0)
                              : _editing == 'marker_size'
                              ? (constraints.maxHeight * .92).clamp(0.0, 352.0)
                              : _isLongPressEditor
                              ? (constraints.maxHeight * .94).clamp(0.0, 520.0)
                              : _isGridStyleEditor
                              ? (constraints.maxHeight * .94).clamp(0.0, 380.0)
                              : _isZoomControlsEditor
                              ? (constraints.maxHeight * .94).clamp(0.0, 436.0)
                              : _isMenuAppearanceEditor
                              ? (constraints.maxHeight * .94).clamp(0.0, 500.0)
                              : _isStatusEditor
                              ? (constraints.maxHeight * .94).clamp(0.0, 478.0)
                              : _editing == 'distance_unit' || _editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference'
                              ? (constraints.maxHeight * .92).clamp(0.0, (_editing == 'pressure' || _editing == 'north_reference') ? 264.0 : ((_editing == 'format_area' || _editing == 'slope') ? 448.0 : (_editing == 'bearing_unit' ? 552.0 : 584.0)))
                              : constraints.maxHeight * (_isCoordinateEditor ? .94 : factor);
                          return Center(
                            child: QuickEntrance(
                              key: ValueKey(_editing),
                              child: Material(
                                key: const Key('settings_mobile_dialog'),
                                color: Colors.white,
                                elevation: 8,
                                borderRadius: BorderRadius.circular(_isLongPressEditor ? 12 : 3),
                                clipBehavior: Clip.antiAlias,
                                child: SizedBox(
                                  width: width,
                                  height: height,
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        height: 56,
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.only(left: 20),
                                                child: Text(
                                                  title,
                                                  style: TextStyle(
                                                    fontSize: _editing == 'distance_unit' || _editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference' ? 20 : 18,
                                                    fontWeight: _editing == 'distance_unit' || _editing == 'format_area' || _editing == 'bearing_unit' || _editing == 'slope' || _editing == 'pressure' || _editing == 'north_reference' ? FontWeight.normal : FontWeight.w600,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                            if (_editing != 'marker_size' && _editing != 'distance_unit' && _editing != 'format_area' && _editing != 'bearing_unit' && _editing != 'slope' && _editing != 'pressure' && _editing != 'north_reference') IconButton(
                                              tooltip: t.close,
                                              onPressed: _back,
                                              icon: const Icon(Icons.close, size: 20),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Expanded(child: _editor(c, rows)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _heading(String label) => Container(
    padding: const EdgeInsets.fromLTRB(12, 9, 12, 4),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
    ),
    child: Text(
      label.toUpperCase(),
      style: const TextStyle(color: Color(0xFF757575), fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  Widget _row(String key, String title, String value, VoidCallback? onTap, {Widget? trailing}) => ListTile(
    key: Key('settings_$key'),
    dense: true,
    visualDensity: VisualDensity.compact,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
    title: Text(title, style: const TextStyle(fontSize: 15, color: Color(0xFF212121))),
    subtitle: Text(
      value,
      style: const TextStyle(fontSize: 12, color: Color(0xFF757575)),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: trailing ?? const Icon(Icons.chevron_right, size: 18),
    enabled: onTap != null,
    onTap: onTap,
  );

  List<_Row> _rows(SettingsConfig c, SettingsService service) {
    final on = t.enabled;
    final off = t.disabled;
    String unit(DistanceUnit v) => switch (v) {
      DistanceUnit.metricAuto => t.metricReference,
      DistanceUnit.imperial => t.englishDecimalMiles,
      DistanceUnit.nautical => t.nauticalMeters,
      DistanceUnit.metricFeetAltitude => t.metricFeetAltitude,
      DistanceUnit.englishFeetMiles => t.englishFeetMiles,
      DistanceUnit.englishDecimalMiles => t.englishDecimalMiles,
      DistanceUnit.englishFeetYardsMiles => t.englishFeetYardsMiles,
      DistanceUnit.englishChains => t.englishChains,
      DistanceUnit.englishMetricAltitude => t.englishMetricAltitude,
      DistanceUnit.englishMetersMiles => t.englishMetersMiles,
      DistanceUnit.nauticalMeters => t.nauticalMeters,
      DistanceUnit.nauticalFeet => t.nauticalFeet,
      DistanceUnit.kilometers => t.kilometers,
      DistanceUnit.feet => t.feet,
      DistanceUnit.miles => t.miles,
    };
    String pattern(LinePattern v) => switch (v) {
      LinePattern.solid => t.solid,
      LinePattern.dashed => t.dashed,
      LinePattern.dotted => t.dotted,
    };
    String position(LabelPosition v) => switch (v) {
      LabelPosition.right => t.right,
      LabelPosition.left => t.left,
      LabelPosition.top => t.top,
    };
    _Row item(String group, String key, String title, String value, {VoidCallback? tap}) =>
        _Row(group, key, title, value, _row(key, title, value, tap ?? () => _edit(key)));
    _Row toggle(
      String group,
      String key,
      String title,
      bool value,
      SettingsConfig Function(SettingsConfig, bool) apply, {
      String? description,
    }) {
      void change(bool next) => unawaited(_change((s) => apply(s, next), key: key));
      final text = description ?? (value ? on : off);
      return _Row(
        group,
        key,
        title,
        text,
        _row(
          key,
          title,
          text,
          () => change(!value),
          trailing: Checkbox(
            value: value,
            onChanged: (next) {
              if (next != null) change(next);
            },
          ),
        ),
      );
    }

    _Row unavailable(String group, String key, String title, {bool checkbox = false}) {
      final trailing = checkbox
          ? const Checkbox(value: null, tristate: true, onChanged: null)
          : const Icon(Icons.chevron_right, size: 18, color: Colors.black26);
      return _Row(group, key, title, t.notImplemented, _row(key, title, t.notImplemented, null, trailing: trailing));
    }

    String numValue(double n, String suffix) => '${n.toStringAsFixed(n == n.roundToDouble() ? 0 : 1)} $suffix';
    return [
      // Units shown first, in the order of the reference.
      item(
        t.unitsTab,
        'coordinate_system',
        t.formatLocation,
        _coordinateOptions().where((choice) => choice.value == c.display.coordinateSystem).firstOrNull?.label ??
            c.display.coordinateSystem,
      ),
      item(
        t.unitsTab,
        'additional_location',
        t.additionalLocation,
        _coordinateOptions(
              additional: true,
            ).where((choice) => choice.value == c.display.additionalCoordinateSystem).firstOrNull?.label ??
            c.display.additionalCoordinateSystem,
      ),
      item(t.unitsTab, 'distance_unit', t.unitsDistance, unit(c.units.distance)),
      item(t.unitsTab, 'format_area', t.formatArea, _areaOptions().firstWhere((option) => option.value == c.units.area).label),
      item(t.unitsTab, 'bearing_unit', t.bearingUnit, switch (c.units.bearing) {
        BearingUnit.degrees => t.bearingDegrees,
        BearingUnit.degreesSigned => t.bearingSigned,
        BearingUnit.quadrants => t.bearingQuadrants,
        BearingUnit.gradians => t.bearingGradians,
        BearingUnit.gradiansSigned => t.gradiansSigned,
        BearingUnit.milsExact => t.milsExact,
        BearingUnit.mils => t.milsNato,
        BearingUnit.milsWarsaw => t.milsWarsaw,
        BearingUnit.milsSwedish => t.milsSwedish,
      }),
      item(t.unitsTab, 'slope', t.slope, _slopeOptions().firstWhere((option) => option.value == c.units.slope).label),
      item(t.unitsTab, 'pressure', t.pressure, _pressureOptions().firstWhere((option) => option.value == c.units.pressure).label),
      item(t.unitsTab, 'north_reference', t.northReference, _northOptions().firstWhere((option) => option.value == c.units.northReference).label),

      unavailable(t.generalSection, 'cache_path', t.cachePath),
      toggle(t.generalSection, 'hide_status_bar', t.hideStatusBar, c.display.hideStatusBar,
          (s, value) => s.copyWith(display: s.display.copyWith(hideStatusBar: value)), description: t.hideStatusBarDescription),
      toggle(t.generalSection, 'on_lock_screen', t.onLockScreen, c.display.showOnLockScreen,
          (s, value) => s.copyWith(display: s.display.copyWith(showOnLockScreen: value)), description: t.onLockScreenDescription),
      toggle(t.generalSection, 'keep_screen_on', t.keepScreenOn, c.display.keepScreenOn,
          (s, value) => s.copyWith(display: s.display.copyWith(keepScreenOn: value)), description: t.keepScreenOnDescription),
      toggle(t.generalSection, 'confirm_exit', t.confirmExit, c.display.confirmExit,
          (s, value) => s.copyWith(display: s.display.copyWith(confirmExit: value)), description: t.confirmExitDescription),
      _Row(
        t.advancedTab,
        'config_file',
        t.configFile,
        service.configFile?.path ?? '',
        ListTile(
          key: const Key('settings_config_file'),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: Text(t.configFile, style: const TextStyle(fontSize: 15)),
          subtitle: SelectableText(
            service.configFile?.path ?? '',
            style: const TextStyle(fontSize: 12, color: Color(0xFF757575)),
          ),
        ),
      ),
      item(t.advancedTab, 'reset', t.reset, t.resetConfirm, tap: () => _edit('reset')),
      item(t.advancedTab, 'export', t.export, t.configFile, tap: _export),

      toggle(
        t.mapSection,
        'circular_scale',
        t.circularScale,
        c.display.circularScale,
        (s, value) => s.copyWith(display: s.display.copyWith(circularScale: value)),
      ),
      item(t.mapSection, 'detail_level', t.detailLevel, _detailLevelLabel(c.display.mapDetailLevel)),
      item(t.mapSection, 'menu_bar_appearance', t.menuBarAppearance, t.menuBarAppearanceDescription),
      item(t.mapSection, 'panel_status_style', t.panelStatusStyle, '${t.statusSize} · ${t.colorLabel}'),
      item(t.mapSection, 'zoom_controls', t.zoomControls, t.zoomControlsDescription),
      item(t.mapSection, 'grid_style', t.gridStyle, t.gridStyleDescription),
      item(
        t.mapSection,
        'long_press_map',
        t.longPressMap,
        c.display.longPressActions.map(_longPressLabel).join(', '),
      ),
      toggle(
        t.mapSection,
        'pinch_zoom',
        t.pinchZoom,
        c.display.pinchZoomEnabled,
        (s, value) => s.copyWith(display: s.display.copyWith(pinchZoomEnabled: value)),
        description: t.pinchZoomDescription,
      ),
      toggle(
        t.mapSection,
        'rotate_gesture',
        t.rotateGesture,
        c.display.rotateGesture,
        (s, value) => s.copyWith(display: s.display.copyWith(rotateGesture: value)),
        description: t.rotateGestureDescription,
      ),
      toggle(
        t.mapSection,
        'perspective_map',
        t.perspectiveMap,
        c.display.perspectiveEnabled,
        (s, value) => s.copyWith(display: s.display.copyWith(perspectiveEnabled: value)),
        description: t.perspectiveMapDescription,
      ),
      toggle(
        t.mapSection,
        'trip_computer_auto_start',
        t.tripComputerAutostart,
        c.display.tripComputerAutoStart,
        (s, value) => s.copyWith(display: s.display.copyWith(tripComputerAutoStart: value)),
        description: t.tripComputerAutostartDescription,
      ),

      item(t.markersSection, 'marker_size', t.markerSize, t.markerSizeDescription),
      item(
        t.markersSection,
        'marker_color',
        t.markerColor,
        t.markerColorDescription,
        tap: () => _chooseMapColor(
          title: t.markerColor,
          initial: Color(service.value.display.markerColorArgb),
          apply: (settings, pick) => settings.copyWith(display: settings.display.copyWith(
            markerColorArgb: pick.reset ? DisplaySettings.defaultMarkerColorArgb : pick.color.toARGB32(),
          )),
        ),
      ),
      item(
        t.markersSection,
        'line_color',
        t.targetColor,
        t.targetColorDescription,
        tap: () => _chooseMapColor(
          title: t.targetColor,
          initial: Color(service.value.line.colorArgb),
          apply: (settings, pick) => settings.copyWith(line: settings.line.copyWith(
            color: pick.reset
                ? TargetLineSettings.defaultColor
                : pick.color.a == 1
                ? colorToHex(pick.color)
                : argbHex(pick.color.toARGB32()),
          )),
        ),
      ),
      item(
        t.markersSection,
        'track_style',
        t.trackStyle,
        t.trackStyleDescription,
        tap: () => _chooseTrackStyle(service.value.display),
      ),
      toggle(
        t.markersSection,
        'marker_outlines',
        t.markerOutlines,
        c.display.markerOutlines,
        (s, value) => s.copyWith(display: s.display.copyWith(markerOutlines: value)),
        description: t.markerOutlinesDescription,
      ),
      toggle(
        t.markersSection,
        'marker_shadows',
        t.markerShadows,
        c.display.markerShadows,
        (s, value) => s.copyWith(display: s.display.copyWith(markerShadows: value)),
        description: t.markerShadowsDescription,
      ),

      unavailable(t.locationSection, 'direction_of_travel', t.directionOfTravel),
      unavailable(t.locationSection, 'auto_return', t.autoReturn, checkbox: true),
      unavailable(t.locationSection, 'previous_locations', t.previousLocations, checkbox: true),
      unavailable(t.locationSection, 'background_disable', t.backgroundDisable, checkbox: true),
      unavailable(t.locationSection, 'egm96', t.egm96, checkbox: true),

      unavailable(t.trackSection, 'loss_warning', t.lossWarning, checkbox: true),
      unavailable(t.trackSection, 'movement_mode', t.movementMode, checkbox: true),
      unavailable(t.trackSection, 'reset_statistics', t.resetStatistics, checkbox: true),
      unavailable(t.trackSection, 'console', t.console, checkbox: true),
      unavailable(t.orientationSection, 'compass_heading', t.compassHeading),

      toggle(
        t.lineSection,
        'line_visible',
        t.lineVisible,
        c.line.visible,
        (s, value) => s.copyWith(line: s.line.copyWith(visible: value)),
      ),
      item(t.lineSection, 'line_width', t.lineWidth, numValue(c.line.widthDp, t.unitDp)),
      item(t.lineSection, 'line_pattern', t.linePattern, pattern(c.line.pattern)),
      item(t.lineSection, 'dash_length', t.dashLength, numValue(c.line.dashDp, t.unitDp)),
      item(t.lineSection, 'gap_length', t.gapLength, numValue(c.line.gapDp, t.unitDp)),
      item(t.lineSection, 'dot_radius', t.dotRadius, numValue(c.line.dotRadiusDp, t.unitDp)),
      toggle(
        t.labelSection,
        'target_status',
        t.targetStatus,
        c.display.targetStatus,
        (s, value) => s.copyWith(display: s.display.copyWith(targetStatus: value)),
      ),
      item(t.labelSection, 'label_position', t.labelPosition, position(c.display.labelPosition)),
      item(t.labelSection, 'label_offset', t.labelOffset, numValue(c.line.labelOffsetDp, t.unitDp)),
      item(t.labelSection, 'label_font_size', t.labelFontSize, numValue(c.display.labelFontSize, 'sp')),
      toggle(
        t.displayTab,
        'center_coordinates',
        t.centerCoordinates,
        c.display.centerCoordinates,
        (s, value) => s.copyWith(display: s.display.copyWith(centerCoordinates: value)),
      ),
      toggle(
        t.displayTab,
        'night_mode',
        t.nightMode,
        c.display.nightMode,
        (s, value) => s.copyWith(display: s.display.copyWith(nightMode: value)),
      ),
      item(t.advancedTab, 'short_precision', t.shortPrecision, '${c.units.shortPrecision}'),
      item(t.advancedTab, 'long_precision', t.longPrecision, '${c.units.longPrecision}'),
      item(t.advancedTab, 'bearing_precision', t.bearingPrecision, '${c.units.bearingPrecision}'),
      item(t.advancedTab, 'earth_radius', t.earthRadius, numValue(c.advanced.earthRadiusMeters, t.unitMeters)),
    ];
  }

  List<_ReferenceChoice<NorthReference>> _northOptions() => [
    _ReferenceChoice(t.northTrue, value: NorthReference.trueNorth),
    _ReferenceChoice(t.northGrid, value: NorthReference.gridNorth),
    _ReferenceChoice(t.northMagnetic, value: NorthReference.magneticNorth),
  ];

  List<_ReferenceChoice<PressureUnit>> _pressureOptions() => [
    _ReferenceChoice(t.pressureHpa, value: PressureUnit.hectopascals),
    _ReferenceChoice(t.pressureMmhg, value: PressureUnit.millimetersMercury),
    _ReferenceChoice(t.pressureInhg, value: PressureUnit.inchesMercury),
  ];

  List<_ReferenceChoice<SlopeUnit>> _slopeOptions() => [
    _ReferenceChoice(t.slopePercent, value: SlopeUnit.percent),
    _ReferenceChoice(t.slopeDegrees, value: SlopeUnit.degrees),
    _ReferenceChoice(t.milsExact, value: SlopeUnit.milsExact),
    _ReferenceChoice(t.milsNato, value: SlopeUnit.milsNato),
    _ReferenceChoice(t.milsWarsaw, value: SlopeUnit.milsWarsaw),
    _ReferenceChoice(t.milsSwedish, value: SlopeUnit.milsSwedish),
    _ReferenceChoice(t.slopeGlideRatio, value: SlopeUnit.glideRatio),
  ];

  List<_ReferenceChoice<AreaUnit>> _areaOptions() => [
    _ReferenceChoice(t.areaMetric, value: AreaUnit.metric),
    _ReferenceChoice(t.areaAres, value: AreaUnit.metricAres),
    _ReferenceChoice(t.areaHectares, value: AreaUnit.metricHectares),
    _ReferenceChoice(t.areaEnglish, value: AreaUnit.english),
    _ReferenceChoice(t.areaEnglishYards, value: AreaUnit.englishYards),
    _ReferenceChoice(t.areaNauticalMetric, value: AreaUnit.nauticalMetric),
    _ReferenceChoice(t.areaNauticalFeet, value: AreaUnit.nauticalFeet),
  ];

  String _detailLevelLabel(MapDetailLevel level) => switch (level) {
    MapDetailLevel.veryLow => t.detailVeryLow,
    MapDetailLevel.low => t.detailLow,
    MapDetailLevel.medium => t.detailMedium,
    MapDetailLevel.high => t.detailHigh,
    MapDetailLevel.veryHigh => t.detailVeryHigh,
  };

  String _coordinateGroupId(String label) => label == t.russiaGroup ? 'russia' : 'world';

  bool get _isDetailLevelEditor => _editing == 'detail_level';

  bool get _isGridStyleEditor => _editing == 'grid_style';

  bool get _isLongPressEditor => _editing == 'long_press_map';

  bool get _isZoomControlsEditor => _editing == 'zoom_controls';

  bool get _isMenuAppearanceEditor => _editing == 'menu_bar_appearance';

  bool get _isStatusEditor => _editing == 'panel_status_style' || _editing == 'panel_status_color';

  bool get _isCoordinateEditor => _editing == 'coordinate_system' || _editing == 'additional_location';

  /// Selection pages share the existing settings editor.
  Widget _referenceChoices<T>(
    T? selected,
    List<_ReferenceChoice<T>> choices,
    void Function(T) apply, {
    bool import = false,
  }) {
    final compactDetailRows = _isDetailLevelEditor && MediaQuery.sizeOf(context).height < 400;
    var coordinateGroup = '';
    final visibleChoices = <_ReferenceChoice<T>>[];
    for (final choice in choices) {
      if (_isCoordinateEditor && choice.isSection) coordinateGroup = choice.label;
      if (!_isCoordinateEditor ||
          choice.isSection ||
          coordinateGroup.isEmpty ||
          coordinateGroup == t.coordinatesGroup ||
          _expandedCoordinateGroups.contains(_coordinateGroupId(coordinateGroup))) {
        visibleChoices.add(choice);
      }
    }
    return Column(
      children: [
        Expanded(
          child: ListView(
            key: const Key('settings_reference_options'),
            padding: EdgeInsets.zero,
            children: [
              for (final choice in visibleChoices)
                if (choice.isSection)
                  if (_isCoordinateEditor && choice.label != t.coordinatesGroup)
                    InkWell(
                      key: ValueKey('settings_coordinate_group_${choice.label}'),
                      onTap: () => setState(() {
                        if (!_expandedCoordinateGroups.remove(_coordinateGroupId(choice.label))) {
                          _expandedCoordinateGroups.add(_coordinateGroupId(choice.label));
                        }
                      }),
                      child: Row(
                        children: [
                          Icon(
                            _expandedCoordinateGroups.contains(_coordinateGroupId(choice.label))
                                ? Icons.keyboard_arrow_down
                                : Icons.chevron_right,
                            size: 20,
                            color: Colors.grey,
                          ),
                          Expanded(child: _heading(choice.label)),
                        ],
                      ),
                    )
                  else
                    _heading(choice.label)
                else
                  ListTile(
                    dense: true,
                    minTileHeight: _isDetailLevelEditor ? (compactDetailRows ? 42 : 48) : null,
                    key: ValueKey('settings_option_${choice.label}'),
                    enabled: choice.value != null,
                    leading: Icon(
                      choice.value != null && choice.value == selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 22,
                    ),
                    title: Text(
                      choice.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: choice.value != null && choice.value == selected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                    subtitle: choice.subtitle == null && choice.value != null
                        ? null
                        : Text(
                            choice.value == null
                                ? [if (choice.subtitle != null) choice.subtitle!, t.notImplemented].join(' · ')
                                : choice.subtitle!,
                            style: const TextStyle(fontSize: 12),
                          ),
                    onTap: choice.value == null
                        ? null
                        : () {
                            apply(choice.value as T);
                            _back();
                          },
                  ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE0E0E0)),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (import) ...[
              Flexible(
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: null,
                  child: Text(t.importLabel, overflow: TextOverflow.ellipsis),
                ),
              ),
              const Spacer(),
            ],
            TextButton(
              key: const Key('settings_options_cancel'),
              style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: _back,
              child: Text(t.cancel),
            ),
          ],
        ),
      ],
    );
  }

  List<_ReferenceChoice<String>> _coordinateOptions({bool additional = false}) {
    return [
      if (additional) _ReferenceChoice<String>(t.noneOption, value: 'none'),
      _ReferenceChoice<String>.section(t.coordinatesGroup),
      _ReferenceChoice<String>(t.latitudeDegrees, value: 'wgs84', subtitle: 'WGS84'),
      _ReferenceChoice<String>(t.latitudeMinutes, value: 'wgs84_dm', subtitle: 'WGS84'),
      _ReferenceChoice<String>(t.latitudeSeconds, value: 'wgs84_dms', subtitle: 'WGS84'),
      const _ReferenceChoice<String>('UTM', value: 'utm', subtitle: 'WGS84'),
      const _ReferenceChoice<String>('MGRS', value: 'mgrs', subtitle: 'WGS84'),
      _ReferenceChoice<String>.section(t.worldGroup),
      const _ReferenceChoice<String>('Maidenhead Locator (QTH)', value: 'maidenhead'),
      const _ReferenceChoice<String>('Open Location Code (OLC)', value: 'open_location_code'),
      const _ReferenceChoice<String>('Geohash', value: 'geohash'),
      const _ReferenceChoice<String>('Geo URI', value: 'geo_uri'),
      const _ReferenceChoice<String>('World Mercator', value: 'world_mercator', subtitle: 'EPSG:3395 · WGS84'),
      const _ReferenceChoice<String>('Pseudo-Mercator', value: 'pseudo_mercator', subtitle: 'EPSG:3857 · WGS84'),
      _ReferenceChoice<String>.section(t.russiaGroup),
      const _ReferenceChoice<String>('Pulkovo 1942 (D)', value: 'pulkovo42_d', subtitle: 'EPSG:4284'),
      const _ReferenceChoice<String>('Pulkovo 1942 (DM)', value: 'pulkovo42_dm', subtitle: 'EPSG:4284'),
      const _ReferenceChoice<String>('Pulkovo 1942 (DMS)', value: 'pulkovo42_dms', subtitle: 'EPSG:4284'),
      _ReferenceChoice<String>(t.sk42Full, value: 'sk42', subtitle: 'Pulkovo 1942'),
      const _ReferenceChoice<String>('Caspian Sea Mercator', subtitle: 'EPSG:3388'),
      const _ReferenceChoice<String>('Pulkovo 1995 (D)', subtitle: 'EPSG:4200'),
      const _ReferenceChoice<String>('Pulkovo 1995 (DM)', subtitle: 'EPSG:4200'),
      const _ReferenceChoice<String>('Pulkovo 1995 (DMS)', subtitle: 'EPSG:4200'),
      const _ReferenceChoice<String>('СК-95 (Gauss-Kruger zones)'),
      const _ReferenceChoice<String>('ПЗ-90 (D)', subtitle: 'EPSG:4740'),
      const _ReferenceChoice<String>('ПЗ-90 (DM)', subtitle: 'EPSG:4740'),
      const _ReferenceChoice<String>('ПЗ-90 (DMS)', subtitle: 'EPSG:4740'),
      _ReferenceChoice<String>(t.russiaPolar, subtitle: 'EPSG:5940'),
      _ReferenceChoice<String>(t.mskStPetersburg, subtitle: 'Pulkovo 1942'),
      for (final zone in [1, 2]) _ReferenceChoice<String>('МСК-01:$zone ${t.republicAdygea}', subtitle: 'Pulkovo 1942'),
      for (final zone in [1, 2])
        _ReferenceChoice<String>('МСК-02:$zone ${t.republicBashkortostan}', subtitle: 'Pulkovo 1942'),
      for (final zone in [1, 2, 3, 4, 5, 6])
        _ReferenceChoice<String>('МСК-03:$zone ${t.republicBuryatia}', subtitle: 'Pulkovo 1942'),
      _ReferenceChoice<String>('МСК-04:1 ${t.republicAltai}', subtitle: 'Pulkovo 1942'),
    ];
  }

  Widget _statusSample(Color background, StatusPanelSize size) {
    final foreground = ThemeData.estimateBrightnessForColor(
      Color.alphaBlend(background, const Color(0xFFE1E8E6)),
    ) == Brightness.dark ? Colors.white : const Color(0xFF25332F);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE1E8E6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(5)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Text(
                '1:25 000',
                style: TextStyle(color: foreground, fontSize: 14 * size.scale),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _statusSizeLabel(StatusPanelSize size) => switch (size) {
    StatusPanelSize.verySmall => t.sizeVerySmall,
    StatusPanelSize.small => t.sizeSmall,
    StatusPanelSize.medium => t.sizeMedium,
    StatusPanelSize.large => t.sizeLarge,
    StatusPanelSize.veryLarge => t.sizeVeryLarge,
  };

  Widget _statusStylePreview(DisplaySettings display) {
    final background = Color(display.statusPanelArgb);
    final selected = display.statusPanelSize;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _statusSample(background, selected),
              _heading(t.statusSize),
              for (final size in StatusPanelSize.values)
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  selected: size == selected,
                  leading: Icon(size == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                  title: Text(_statusSizeLabel(size)),
                  onTap: () {
                    unawaited(_change((s) => s.copyWith(display: s.display.copyWith(statusPanelSize: size))));
                    _back();
                  },
                ),
              const Divider(height: 1),
              ListTile(
                key: const Key('settings_status_color'),
                title: Text(t.colorLabel),
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor: const Color(0xFF9AA8A4),
                  child: CircleAvatar(radius: 11, backgroundColor: background),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _edit('panel_status_color'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Row(
          children: [
            TextButton(
              key: const Key('settings_status_reset'),
              onPressed: () {
                const defaults = DisplaySettings();
                unawaited(_change((s) => s.copyWith(display: s.display.copyWith(
                  statusPanelSize: defaults.statusPanelSize,
                  statusPanelArgb: defaults.statusPanelArgb,
                ))));
                _back();
              },
              child: Text(t.resetAction),
            ),
            const Spacer(),
            TextButton(key: const Key('settings_status_ok'), onPressed: _back, child: Text(t.okAction)),
          ],
        ),
      ],
    );
  }

  Widget _statusColorSample(String label, Color color, Key key) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 4),
      DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFE1E8E6),
          border: Border.all(color: const Color(0xFF9AA8A4)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: DecoratedBox(
            key: key,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            child: const SizedBox(height: 18),
          ),
        ),
      ),
    ],
  );

  Widget _statusColorPreview(DisplaySettings display) {
    const palette = [
      Colors.red, Colors.pink, Colors.purple, Colors.blue, Colors.lightBlue, Colors.cyan,
      Colors.green, Colors.lightGreen, Colors.yellow, Colors.orange, Colors.grey, Colors.black,
    ];
    final color = _statusColorDraft;
    final hue = HSVColor.fromAHSV(1, color.hue, 1, 1).toColor();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _statusSample(color.toColor(), display.statusPanelSize),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, constraints) {
                const height = 96.0;
                void select(Offset point) {
                  setState(() => _statusColorDraft = color
                      .withSaturation((point.dx / constraints.maxWidth).clamp(0.0, 1.0))
                      .withValue((1 - point.dy / height).clamp(0.0, 1.0)));
                }

                return ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: GestureDetector(
                    onTapDown: (event) => select(event.localPosition),
                    onPanUpdate: (event) => select(event.localPosition),
                    child: SizedBox(
                      height: height,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white, hue])),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black],
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment(color.saturation * 2 - 1, 1 - color.value * 2),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: color.withAlpha(1).toColor(),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const SizedBox.square(dimension: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Colors.red, Colors.yellow, Colors.green, Colors.cyan, Colors.blue, Colors.purple, Colors.red,
                  ]),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: Slider(
                  value: color.hue,
                  max: 360,
                  onChanged: (value) => setState(() => _statusColorDraft = color.withHue(value)),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _statusColorSample(t.colorBefore, Color(display.statusPanelArgb), const Key('settings_status_color_before'))),
                  const SizedBox(width: 8),
                  Expanded(child: _statusColorSample(t.colorAfter, color.toColor(), const Key('settings_status_color_after'))),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final swatch in palette)
                    InkWell(
                      key: ValueKey(swatch),
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _statusColorDraft = HSVColor.fromColor(swatch).withAlpha(color.alpha)),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: CircleAvatar(radius: 12, backgroundColor: swatch),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text('${(color.alpha * 100).round()}% ${t.opacityLabel}'),
              Slider(
                value: color.alpha,
                onChanged: (value) => setState(() => _statusColorDraft = color.withAlpha(value)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() => _statusColorDraft = HSVColor.fromColor(Color(const DisplaySettings().statusPanelArgb))),
              child: Text(t.resetAction),
            ),
            const Spacer(),
            TextButton(key: const Key('settings_color_cancel'), onPressed: _back, child: Text(t.cancel)),
            TextButton(
              key: const Key('settings_status_color_ok'),
              onPressed: () {
                final argb = color.toColor().toARGB32();
                unawaited(_change((s) => s.copyWith(display: s.display.copyWith(statusPanelArgb: argb))));
                _back();
              },
              child: Text(t.okAction),
            ),
          ],
        ),
      ],
    );
  }

  Widget _choices<T>(T selected, List<(T, String)> choices, void Function(T) apply) => ListView(
    padding: EdgeInsets.zero,
    children: [
      for (final option in choices)
        ListTile(
          dense: true,
          key: Key('settings_choice_${option.$1}'),
          title: Text(option.$2, style: const TextStyle(fontSize: 14)),
          leading: Icon(option.$1 == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20),
          onTap: () {
            apply(option.$1);
            _back();
          },
        ),
    ],
  );

  Widget _slider(
    double value,
    double min,
    double max,
    int divisions,
    SettingsConfig Function(SettingsConfig, double) apply,
    String unit,
  ) {
    final current = _sliderDraft ?? value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${current.toStringAsFixed(current == current.roundToDouble() ? 0 : 1)} $unit',
          style: const TextStyle(fontSize: 14),
        ),
        Slider(
          key: const Key('settings_live_slider'),
          min: min,
          max: max,
          divisions: divisions,
          value: current.clamp(min, max),
          onChanged: (v) => _slide(v, apply),
          onChangeEnd: (_) => _flushSlider(),
        ),
      ],
    );
  }

  String _longPressLabel(LongPressMapAction action) => switch (action) {
    LongPressMapAction.mapOnly => t.longPressMapOnly,
    LongPressMapAction.target => t.longPressTarget,
    LongPressMapAction.screensaver => t.longPressScreensaver,
    LongPressMapAction.detailUp => t.longPressDetailUp,
    LongPressMapAction.detailDown => t.longPressDetailDown,
    LongPressMapAction.waypoint => t.longPressWaypoint,
    LongPressMapAction.photo => t.longPressPhoto,
    LongPressMapAction.audio => t.longPressAudio,
  };

  Widget _editor(SettingsConfig c, List<_Row> rows) {
    switch (_editing) {
      case 'marker_size':
        return Column(
          children: [
            Expanded(
              child: _choices(
                c.display.markerSize,
                [
                  (MarkerSize.verySmall, t.markerSizeVerySmall),
                  (MarkerSize.small, t.markerSizeSmall),
                  (MarkerSize.medium, t.markerSizeMedium),
                  (MarkerSize.large, t.markerSizeLarge),
                  (MarkerSize.veryLarge, t.markerSizeVeryLarge),
                ],
                (size) => unawaited(_change((s) => s.copyWith(display: s.display.copyWith(markerSize: size)))),
              ),
            ),
            const Divider(height: 1),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: TextButton(onPressed: _back, child: Text(t.cancel)),
              ),
            ),
          ],
        );
      case 'long_press_map':
        final selected = c.display.longPressActions;
        const groups = LongPressMapAction.groups;
        return Column(
          children: [
            Expanded(
              child: ListView(
                key: const Key('long_press_actions'),
                padding: const EdgeInsets.only(bottom: 5),
                children: [
                  for (final (index, group) in groups.indexed) ...[
                    if (index != 0) Divider(height: 9, color: Theme.of(context).colorScheme.outlineVariant),
                    for (final action in group)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: CheckboxListTile(
                          key: ValueKey('long_press_option_${action.index}'),
                          dense: true,
                          visualDensity: VisualDensity.standard,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                          controlAffinity: ListTileControlAffinity.leading,
                          value: selected.contains(action),
                          onChanged: (value) {
                            if (value == null || (!value && selected.length == 1)) return;
                            unawaited(
                              _change((s) => s.copyWith(display: s.display.setLongPressAction(action, value))),
                            );
                          },
                          title: Text(_longPressLabel(action), style: const TextStyle(fontSize: 15)),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            SizedBox(
              height: 56,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: TextButton(onPressed: _back, child: Text(t.okAction)),
                ),
              ),
            ),
          ],
        );
      case 'line_width':
        return _slider(c.line.widthDp, .5, 12, 23, (s, v) => s.copyWith(line: s.line.copyWith(widthDp: v)), t.unitDp);
      case 'dash_length':
        return _slider(c.line.dashDp, 1, 40, 39, (s, v) => s.copyWith(line: s.line.copyWith(dashDp: v)), t.unitDp);
      case 'gap_length':
        return _slider(c.line.gapDp, 1, 40, 39, (s, v) => s.copyWith(line: s.line.copyWith(gapDp: v)), t.unitDp);
      case 'dot_radius':
        return _slider(
          c.line.dotRadiusDp,
          1,
          24,
          23,
          (s, v) => s.copyWith(line: s.line.copyWith(dotRadiusDp: v)),
          t.unitDp,
        );
      case 'label_offset':
        return _slider(
          c.line.labelOffsetDp,
          0,
          48,
          48,
          (s, v) => s.copyWith(line: s.line.copyWith(labelOffsetDp: v)),
          t.unitDp,
        );
      case 'label_font_size':
        return _slider(
          c.display.labelFontSize,
          10,
          28,
          18,
          (s, v) => s.copyWith(display: s.display.copyWith(labelFontSize: v)),
          'sp',
        );
      case 'earth_radius':
        return _slider(
          c.advanced.earthRadiusMeters,
          6000000,
          7000000,
          100,
          (s, v) => s.copyWith(advanced: s.advanced.copyWith(earthRadiusMeters: v)),
          t.unitMeters,
        );
      case 'line_pattern':
        return _choices(c.line.pattern, [
          (LinePattern.solid, t.solid),
          (LinePattern.dashed, t.dashed),
          (LinePattern.dotted, t.dotted),
        ], (v) => unawaited(_change((s) => s.copyWith(line: s.line.copyWith(pattern: v)))));
      case 'distance_unit':
        final selectedDistance = switch (c.units.distance) {
          DistanceUnit.englishDecimalMiles => DistanceUnit.imperial,
          DistanceUnit.nauticalMeters => DistanceUnit.nautical,
          _ => c.units.distance,
        };
        return _referenceChoices<DistanceUnit>(selectedDistance, [
          _ReferenceChoice(t.metricReference, value: DistanceUnit.metricAuto),
          _ReferenceChoice(t.metricFeetAltitude, value: DistanceUnit.metricFeetAltitude),
          _ReferenceChoice(t.englishFeetMiles, value: DistanceUnit.englishFeetMiles),
          _ReferenceChoice(t.englishDecimalMiles, value: DistanceUnit.imperial),
          _ReferenceChoice(t.englishFeetYardsMiles, value: DistanceUnit.englishFeetYardsMiles),
          _ReferenceChoice(t.englishChains, value: DistanceUnit.englishChains),
          _ReferenceChoice(t.englishMetricAltitude, value: DistanceUnit.englishMetricAltitude),
          _ReferenceChoice(t.englishMetersMiles, value: DistanceUnit.englishMetersMiles),
          _ReferenceChoice(t.nauticalMeters, value: DistanceUnit.nautical),
          _ReferenceChoice(t.nauticalFeet, value: DistanceUnit.nauticalFeet),
          if (const {DistanceUnit.kilometers, DistanceUnit.feet, DistanceUnit.miles}.contains(c.units.distance))
            _ReferenceChoice(rows.firstWhere((row) => row.key == 'distance_unit').value, value: c.units.distance),
        ], (v) => unawaited(_change((s) => s.copyWith(units: s.units.copyWith(distance: v)))));
      case 'format_area':
        return _referenceChoices<AreaUnit>(c.units.area, _areaOptions(),
          (value) => unawaited(_change((settings) => settings.copyWith(units: settings.units.copyWith(area: value)))));
      case 'slope':
        return _referenceChoices<SlopeUnit>(c.units.slope, _slopeOptions(),
          (value) => unawaited(_change((settings) => settings.copyWith(units: settings.units.copyWith(slope: value)))));
      case 'pressure':
        return _referenceChoices<PressureUnit>(c.units.pressure, _pressureOptions(),
          (value) => unawaited(_change((settings) => settings.copyWith(units: settings.units.copyWith(pressure: value)))));
      case 'north_reference':
        return _referenceChoices<NorthReference>(c.units.northReference, _northOptions(),
          (value) => unawaited(_change((settings) => settings.copyWith(units: settings.units.copyWith(northReference: value)))));
      case 'detail_level':
        return _referenceChoices<MapDetailLevel>(
          c.display.mapDetailLevel,
          [
            for (final level in MapDetailLevel.values)
              _ReferenceChoice(_detailLevelLabel(level), value: level),
          ],
          (value) => unawaited(_change((s) => s.copyWith(display: s.display.copyWith(mapDetailLevel: value)))),
        );
      case 'grid_style':
        return GridStylePreview(
          density: c.display.gridDensity,
          labels: c.display.gridAuxiliaryLabels,
          onApply: (density, labels) {
            unawaited(_change((s) => s.copyWith(
              display: s.display.copyWith(gridDensity: density, gridAuxiliaryLabels: labels),
            )));
            _back();
          },
        );
      case 'zoom_controls':
        return ZoomControlsPreview(
          initial: c.display.zoomControls,
          onApply: (value) {
            unawaited(_change((s) => s.copyWith(display: s.display.copyWith(zoomControls: value))));
            _back();
          },
        );
      case 'menu_bar_appearance':
        return MenuAppearancePreview(
          initialStyle: c.display.menuBarStyle,
          onApply: (style) {
            unawaited(_change((settings) => settings.copyWith(display: settings.display.copyWith(menuBarStyle: style))));
            _back();
          },
        );
      case 'panel_status_style':
        return _statusStylePreview(c.display);
      case 'panel_status_color':
        return _statusColorPreview(c.display);
      case 'bearing_unit':
        return _referenceChoices<BearingUnit>(c.units.bearing, [
          _ReferenceChoice(t.bearingDegrees, value: BearingUnit.degrees),
          _ReferenceChoice(t.bearingSigned, value: BearingUnit.degreesSigned),
          _ReferenceChoice(t.bearingQuadrants, value: BearingUnit.quadrants),
          _ReferenceChoice(t.bearingGradians, value: BearingUnit.gradians),
          _ReferenceChoice(t.gradiansSigned, value: BearingUnit.gradiansSigned),
          _ReferenceChoice(t.milsExact, value: BearingUnit.milsExact),
          _ReferenceChoice(t.milsNato, value: BearingUnit.mils),
          _ReferenceChoice(t.milsWarsaw, value: BearingUnit.milsWarsaw),
          _ReferenceChoice(t.milsSwedish, value: BearingUnit.milsSwedish),
        ], (v) => unawaited(_change((s) => s.copyWith(units: s.units.copyWith(bearing: v)))));
      case 'additional_location':
        return _referenceChoices<String>(
          c.display.additionalCoordinateSystem,
          _coordinateOptions(additional: true),
          (v) => unawaited(
            _change(
              (s) => s.copyWith(
                display: s.display.copyWith(
                  additionalCoordinateSystem: v,
                  additionalCoordinatesVisible: v != 'none',
                  secondaryCoordinateGridVisible: v != 'none',
                ),
              ),
            ),
          ),
          import: true,
        );
      case 'label_position':
        return _choices(c.display.labelPosition, [
          (LabelPosition.right, t.right),
          (LabelPosition.left, t.left),
          (LabelPosition.top, t.top),
        ], (v) => unawaited(_change((s) => s.copyWith(display: s.display.copyWith(labelPosition: v)))));
      case 'coordinate_system':
        return _referenceChoices<String>(
          c.display.coordinateSystem,
          _coordinateOptions(),
          (v) => unawaited(
            _change(
              (s) => s.copyWith(
                display: s.display.copyWith(coordinateSystem: v, centerCoordinates: true, coordinateGridVisible: true),
              ),
            ),
          ),
          import: true,
        );
      case 'short_precision':
      case 'long_precision':
      case 'bearing_precision':
        final key = _editing!;
        final selected = key == 'short_precision'
            ? c.units.shortPrecision
            : key == 'long_precision'
            ? c.units.longPrecision
            : c.units.bearingPrecision;
        return _choices(
          selected,
          [for (var i = 0; i <= 3; i++) (i, '$i')],
          (v) => unawaited(
            _change(
              (s) => s.copyWith(
                units: key == 'short_precision'
                    ? s.units.copyWith(shortPrecision: v)
                    : key == 'long_precision'
                    ? s.units.copyWith(longPrecision: v)
                    : s.units.copyWith(bearingPrecision: v),
              ),
            ),
          ),
        );
      case 'reset':
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.resetConfirm),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(onPressed: _back, child: Text(t.cancel)),
                  TextButton(
                    key: const Key('settings_confirm_reset'),
                    onPressed: () async {
                      try {
                        await ref.read(settingsServiceProvider).reset();
                        if (mounted) _back();
                      } catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.settingsError)));
                        }
                      }
                    },
                    child: Text(t.confirmReset),
                  ),
                ],
              ),
            ],
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _ReferenceChoice<T> {
  const _ReferenceChoice(this.label, {this.value, this.subtitle}) : isSection = false;
  const _ReferenceChoice.section(this.label) : value = null, subtitle = null, isSection = true;
  final String label;
  final T? value;
  final String? subtitle;
  final bool isSection;
}

class _Row {
  const _Row(this.group, this.key, this.title, this.value, this.child);
  final String group, key, title, value;
  final Widget child;
}
