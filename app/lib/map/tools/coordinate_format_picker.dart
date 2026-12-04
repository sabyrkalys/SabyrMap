import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../landmarks/settings/app_settings.dart';
import '../../theme/app_text_scaler.dart';
import 'crs_catalog.dart';
import 'crs_definition.dart';
import 'map_search_format.dart';

class CoordinateFormatSelection {
  const CoordinateFormatSelection.none() : mode = null, crs = null;
  const CoordinateFormatSelection.mode(this.mode) : crs = null;
  const CoordinateFormatSelection.crs(this.crs) : mode = null;
  final MapSearchFormat? mode;
  final CrsDefinition? crs;
}

const _ink = Color(0xFF212121), _gray = Color(0xFF757575), _accent = Color(0xFF009688);
const _label = TextStyle(fontSize: 16 / AppTextScaler.factor, color: _ink, letterSpacing: .37, height: 1.33);
const _small = TextStyle(fontSize: 12 / AppTextScaler.factor, color: _gray, letterSpacing: 0, height: 1.4);

class CoordinateFormatPicker extends StatefulWidget {
  const CoordinateFormatPicker({
    super.key,
    required this.selected,
    this.selectedCrs,
    this.settings,
    this.loadCatalog,
    this.coordinatesOnly = false,
    this.allowNone = false,
    this.noneSelected = false,
    this.embedded = false,
    this.onSelected,
    this.onCancel,
  });
  final bool coordinatesOnly, allowNone, noneSelected, embedded;
  final ValueChanged<CoordinateFormatSelection>? onSelected;
  final VoidCallback? onCancel;
  final MapSearchFormat selected;
  final CrsDefinition? selectedCrs;
  final AppSettings? settings;
  final Future<CrsCatalog> Function()? loadCatalog;
  @override
  State<CoordinateFormatPicker> createState() => _CoordinateFormatPickerState();
}

class _CoordinateFormatPickerState extends State<CoordinateFormatPicker> {
  CrsCatalog? _catalog;
  bool _loadFailed = false;
  final _expanded = <String>{};
  final _scroll = ScrollController();
  AppLocalizations get t => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  Object get _selected {
    if (widget.noneSelected) return 'none';
    final crs = widget.selectedCrs;
    if (crs == null) return widget.selected;
    final row = _rows().where((row) => row.crs?.id == crs.id).firstOrNull;
    // One CRS may occur under several countries. Keep the radio values unique
    // while showing a single active choice across the expanded catalog.
    return (crs.id, row?.entryGroup ?? '');
  }

  @override
  void initState() {
    super.initState();
    final country = widget.selectedCrs?.groups.firstOrNull;
    if (country != null) _expanded.add(country);
    _load();
  }

  Future<void> _load() async {
    try {
      final catalog = await (widget.loadCatalog?.call() ?? CrsCatalog.load(settings: widget.settings));
      if (!mounted) {
        catalog.dispose();
        return;
      }
      setState(() {
        _catalog = catalog;
        _loadFailed = false;
        if (catalog.imported.any((item) => item.id == widget.selectedCrs?.id)) _expanded.add('imported');
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _catalog?.dispose();
    super.dispose();
  }

  void _complete(CoordinateFormatSelection selection) {
    if (widget.onSelected case final callback?) {
      callback(selection);
    } else {
      Navigator.pop(context, selection);
    }
  }

  void _choose(Object? value) {
    if (value == 'none') _complete(const CoordinateFormatSelection.none());
    if (value is MapSearchFormat) _complete(CoordinateFormatSelection.mode(value));
    if (value case (String id, String _)) {
      final crs = _catalog?.byId(id);
      if (crs != null && crs.available) _complete(CoordinateFormatSelection.crs(crs));
    }
  }

  List<_Row> _rows() {
    final catalog = _catalog;
    final rows = <_Row>[
      if (widget.allowNone) _Row.none(t.noneOption),
      if (!widget.coordinatesOnly) ...[
        _Row.section(t.mapToolNameSearch),
        const _Row.mode(MapSearchFormat.name),
        const _Row.mode(MapSearchFormat.onScreen),
        _Row.section(t.mapToolProjectLocation),
        for (final mode in MapSearchFormat.values.where((m) => m.projection != null)) _Row.mode(mode),
      ],
      _Row.section(t.coordinatesGroup),
      for (final mode in [
        MapSearchFormat.wgs84,
        MapSearchFormat.degreesMinutes,
        MapSearchFormat.degreesMinutesSeconds,
        MapSearchFormat.utm,
        MapSearchFormat.mgrs,
      ])
        _Row.mode(mode),
      const _Row.group('world', 'WORLD'),
      if (_expanded.contains('world'))
        for (final mode in [
          MapSearchFormat.maidenhead,
          MapSearchFormat.openLocationCode,
          MapSearchFormat.geohash,
          MapSearchFormat.geoUri,
          MapSearchFormat.worldMercator,
          MapSearchFormat.pseudoMercator,
        ])
          _Row.mode(mode),
      const _Row.group('utm', 'UTM ZONES'),
      if (_expanded.contains('utm') && catalog != null) ...catalog.inGroup('utm').map((crs) => _Row.crs(crs, 'utm')),
      const _Row.group('polar', 'POLAR'),
      if (_expanded.contains('polar') && catalog != null)
        ...catalog.inGroup('polar').map((crs) => _Row.crs(crs, 'polar')),
      if (catalog != null)
        for (final group in catalog.groups) ...[
          _Row.group(group.id, group.label),
          if (_expanded.contains(group.id)) ...[
            if (group.id == 'RU')
              for (final mode in [
                MapSearchFormat.pulkovo42D,
                MapSearchFormat.pulkovo42Dm,
                MapSearchFormat.pulkovo42Dms,
                MapSearchFormat.sk42,
              ])
                _Row.mode(mode),
            ...catalog.inGroup(group.id).map((crs) => _Row.crs(crs, group.id)),
          ],
        ],
      if (catalog != null && catalog.imported.isNotEmpty) ...[
        _Row.group('imported', t.crsImported.toUpperCase()),
        if (_expanded.contains('imported')) ...catalog.imported.map((crs) => _Row.crs(crs, 'imported')),
      ],
      if (_loadFailed) _Row.message(t.crsCatalogFailed),
    ];
    return rows;
  }

  String _unit(String value) => switch (value) {
    'metre' || 'meter' || 'm' => t.crsMeter,
    'degree' => '°',
    'foot' || 'ft' => 'ft',
    'US survey foot' || 'us-ft' => 'US ft',
    _ => value,
  };

  Widget _item(_Row row) {
    if (row.section != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: _rule(row.section!.toUpperCase()),
      );
    }
    if (row.message != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(row.message!, style: _small),
      );
    }
    if (row.groupId case final id?) {
      return InkWell(
        key: Key('crs_group_$id'),
        onTap: () => setState(() {
          _expanded.contains(id) ? _expanded.remove(id) : _expanded.add(id);
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Icon(_expanded.contains(id) ? Icons.expand_less : Icons.expand_more, color: _gray, size: 20),
              const SizedBox(width: 4),
              Expanded(child: _rule(row.label!)),
            ],
          ),
        ),
      );
    }
    final mode = row.mode, crs = row.crs;
    final Object value = mode ?? (crs == null ? 'none' : (crs.id, row.entryGroup!));
    final enabled = crs?.available ?? true;
    final title = row.label ?? mode?.label(t) ?? crs!.name;
    final subtitle = mode == null && crs == null
        ? null
        : mode == null
        ? [crs!.id, crs.datum, _unit(crs.unit), if (!enabled) t.crsUnavailable].where((v) => v.isNotEmpty).join(' · ')
        : mode.subtitle(t);
    return InkWell(
      key: Key(
        mode != null
            ? 'map_search_format_${mode.name}'
            : crs == null
            ? 'crs_none'
            : 'crs_entry_${crs.id}_${row.entryGroup}',
      ),
      onTap: enabled ? () => _choose(value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Radio<Object>(
                  value: value,
                  enabled: enabled,
                  activeColor: _ink,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: enabled ? _label : _label.copyWith(color: _gray),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: _small.copyWith(fontSize: 10 / AppTextScaler.factor, fontStyle: FontStyle.italic),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (mode == MapSearchFormat.name)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.cloud_outlined, color: _ink, size: 24),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rule(String text) => Row(
    children: [
      Flexible(
        child: Text(text, style: _small, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(width: 6),
      const Expanded(child: Divider(height: 1, color: Color(0xFFE0E0E0))),
    ],
  );

  Future<void> _import() async {
    final catalog = _catalog;
    if (catalog == null) return;
    final result = await showDialog<CrsDefinition>(
      context: context,
      builder: (_) => _ImportCrsDialog(catalog: catalog),
    );
    if (!mounted) return;
    if (result != null) {
      final builtIn = switch (result.id) {
        'EPSG:4326' => MapSearchFormat.wgs84,
        'EPSG:3857' => MapSearchFormat.pseudoMercator,
        'EPSG:3395' => MapSearchFormat.worldMercator,
        _ => null,
      };
      _complete(builtIn == null ? CoordinateFormatSelection.crs(result) : CoordinateFormatSelection.mode(builtIn));
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    return _PickerWindow(
      embedded: widget.embedded,
      title: t.formatLocation,
      actions: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: _button(t.importLabel, _catalog == null ? null : _import, key: const Key('crs_import')),
          ),
        ),
        _button(
          t.cancel,
          widget.onCancel ?? () => Navigator.pop(context),
          key: widget.embedded ? const Key('settings_options_cancel') : null,
        ),
      ],
      child: Column(
        children: [
          if (_catalog == null && !_loadFailed) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RadioGroup<Object>(
              groupValue: _selected,
              onChanged: _choose,
              child: ListView.builder(
                key: widget.embedded ? const Key('settings_reference_options') : const Key('crs_catalog_list'),
                controller: _scroll,
                padding: EdgeInsets.zero,
                itemCount: rows.length,
                itemBuilder: (_, i) => _item(rows[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row {
  const _Row.none(this.label)
    : entryGroup = null,
      mode = null,
      crs = null,
      groupId = null,
      section = null,
      message = null;
  const _Row.section(this.section)
    : entryGroup = null,
      mode = null,
      crs = null,
      groupId = null,
      label = null,
      message = null;
  const _Row.mode(this.mode)
    : entryGroup = null,
      section = null,
      crs = null,
      groupId = null,
      label = null,
      message = null;
  const _Row.crs(this.crs, this.entryGroup) : section = null, mode = null, groupId = null, label = null, message = null;
  const _Row.group(this.groupId, this.label)
    : entryGroup = null,
      section = null,
      mode = null,
      crs = null,
      message = null;
  const _Row.message(this.message)
    : entryGroup = null,
      section = null,
      mode = null,
      crs = null,
      groupId = null,
      label = null;
  final String? section, groupId, label, message;
  final String? entryGroup;
  final MapSearchFormat? mode;
  final CrsDefinition? crs;
}

Widget _button(String label, VoidCallback? callback, {Key? key}) => TextButton(
  key: key,
  style: TextButton.styleFrom(
    foregroundColor: _accent,
    minimumSize: const Size(64, 54),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    textStyle: const TextStyle(fontSize: 14 / AppTextScaler.factor, fontWeight: FontWeight.w400, letterSpacing: .84),
  ),
  onPressed: callback,
  child: Text(label.toUpperCase()),
);

class _PickerWindow extends StatelessWidget {
  const _PickerWindow({required this.title, required this.child, required this.actions, this.embedded = false});
  final bool embedded;
  final String title;
  final Widget child;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    if (embedded) {
      return Column(
        children: [
          Expanded(child: child),
          const Divider(height: 1, color: Color(0xFFE0E0E0)),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Row(children: actions),
          ),
        ],
      );
    }
    final size = MediaQuery.sizeOf(context), insets = MediaQuery.viewInsetsOf(context);
    return Dialog(
      constraints: BoxConstraints(maxWidth: size.shortestSide * .85625),
      insetPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: size.height - insets.bottom - 32,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 20 / AppTextScaler.factor,
                  color: _ink,
                  letterSpacing: 1.17,
                  height: 1.28,
                ),
              ),
            ),
            Expanded(child: child),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Row(children: actions),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportCrsDialog extends StatefulWidget {
  const _ImportCrsDialog({required this.catalog});
  final CrsCatalog catalog;
  @override
  State<_ImportCrsDialog> createState() => _ImportCrsDialogState();
}

class _ImportCrsDialogState extends State<_ImportCrsDialog> {
  final _text = TextEditingController();
  bool _busy = false;
  CrsImportFailure? _failure;
  AppLocalizations get t => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      final crs = await widget.catalog.importDescription(_text.text);
      if (mounted) Navigator.pop(context, crs);
    } on CrsImportException catch (error) {
      if (mounted) {
        setState(() {
          _failure = error.reason;
          _busy = false;
        });
      }
    }
  }

  Future<void> _remove() async {
    final catalog = widget.catalog;
    final chosen = <String>{};
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(t.crsRemoveTitle),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (catalog.imported.isEmpty) Text(t.crsNoImports),
                for (final entry in catalog.imported)
                  CheckboxListTile(
                    value: chosen.contains(entry.id),
                    title: Text(entry.name),
                    subtitle: Text(entry.id),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) => update(() {
                      v == true ? chosen.add(entry.id) : chosen.remove(entry.id);
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            _button(t.cancel, () => Navigator.pop(context, false)),
            _button(t.crsRemove, chosen.isEmpty ? null : () => Navigator.pop(context, true)),
          ],
        ),
      ),
    );
    if (delete == true) {
      try {
        await catalog.removeImported(chosen);
      } on CrsImportException catch (error) {
        if (mounted) setState(() => _failure = error.reason);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Dialog(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).shortestSide * .85625),
      insetPadding: EdgeInsets.symmetric(horizontal: 8, vertical: MediaQuery.sizeOf(context).height < 500 ? 4 : 24),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.crsImportTitle,
              style: const TextStyle(fontSize: 20 / AppTextScaler.factor, color: _ink),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(t.crsImportDescription, style: _label),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('crs_import_text'),
                      controller: _text,
                      autofocus: true,
                      enabled: !_busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLines: 3,
                      minLines: 1,
                      maxLength: 131072,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: 'PROJCS[…], +proj=…, 3786, SR-ORG:6864, …',
                        counterText: '',
                        border: const UnderlineInputBorder(),
                        enabledBorder: const UnderlineInputBorder(),
                        focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 2)),
                      ),
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    if (_failure != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          switch (_failure!) {
                            CrsImportFailure.invalid => t.crsImportInvalid,
                            CrsImportFailure.unsupported => t.crsUnavailable,
                            CrsImportFailure.network => t.crsImportNetwork,
                            CrsImportFailure.storage => t.crsImportStorage,
                          },
                          key: const Key('crs_import_error'),
                          style: _small.copyWith(color: Colors.red.shade700),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final actions = [
                  _button(t.crsRemoveMore, _busy ? null : _remove),
                  _button(t.cancel, _busy ? null : () => Navigator.pop(context)),
                  _button('OK', _busy ? null : _submit, key: const Key('crs_import_confirm')),
                ];
                return constraints.maxWidth < 300
                    ? Wrap(alignment: WrapAlignment.end, children: actions)
                    : Row(children: [actions.first, const Spacer(), ...actions.skip(1)]);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
