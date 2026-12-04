import 'package:flutter/material.dart';

import 'map_tool.dart';
import 'map_tool_icon.dart';

import '../../l10n/app_localizations.dart';
import '../../navigation/measure/measure_state.dart';
import '../../settings/settings_model.dart';
import '../../navigation/measure/measurement_format.dart';
import '../../theme/app_text_scaler.dart';
import '../drawing/set_panel.dart';
import '../geo_utils.dart';
import '../screens/layers_panel.dart' show onScreenPanelBackground;

class MeasurementPanel extends StatelessWidget {
  const MeasurementPanel({
    super.key,
    required this.state,
    required this.onPosition,
    required this.onDelete,
    required this.onSave,
    required this.onClose,
    required this.onClear,
    required this.onSearch,
    this.onHelp,
    this.units = const UnitSettings(),
  });
  final MeasureState state;
  final VoidCallback onPosition, onDelete, onSave, onClose, onClear, onSearch;
  final UnitSettings units;
  final VoidCallback? onHelp;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    if (state.mode == MeasureMode.distance) return _distancePanel(context, t);
    final segment = state.segments.lastOrNull;
    final compact = TextButton.styleFrom(
      minimumSize: Size.zero,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    );
    return Container(
      key: const Key('measurement_panel'),
      padding: EdgeInsets.fromLTRB(12, 8, 8, 8 + SetPanel.bottomInset(context)),
      decoration: const BoxDecoration(
        color: onScreenPanelBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.trending_up),
              const SizedBox(width: 8),
              Expanded(child: Text(state.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
              IconButton(
                key: const Key('measurement_search'),
                tooltip: t.measurementPositions,
                onPressed: state.saving ? null : onSearch,
                icon: const Icon(Icons.search),
              ),
              IconButton(
                key: const Key('measurement_save'),
                tooltip: t.measurementSave,
                onPressed: !state.busy && !state.saving && state.points.length >= 2 ? onSave : null,
                icon: const Icon(Icons.check),
              ),
              IconButton(
                key: const Key('measurement_clear'),
                tooltip: t.measurementClear,
                onPressed: state.saving ? null : onClear,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
              IconButton(
                key: const Key('measurement_close'),
                tooltip: t.close,
                onPressed: state.saving ? null : onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            '${t.measurementPointCount(state.points.length)} · ${formatDistance(state.totalDistanceMeters, units, languageCode: t.localeName)}',
          ),
          if (segment != null)
            Text(
              '${t.measurementRise}: ${segment.riseMeters == null ? '—' : formatElevation(segment.riseMeters!, units, languageCode: t.localeName)} · ${t.mapToolSlope}: ${segment.slopePercent == null ? '—' : formatSlope(segment.slopePercent!, units.slope, precision: units.shortPrecision)}',
            ),
          Text(t.measurementDemHint, style: Theme.of(context).textTheme.bodySmall),
          if (state.segments.any((segment) => segment.slopePercent == null)) Text(t.measurementNoElevation),
          if (state.busy || state.saving) const LinearProgressIndicator(),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: const Key('measurement_position'),
                  style: compact,
                  onPressed: state.busy || state.saving ? null : onPosition,
                  icon: const Icon(Icons.add),
                  label: Text(t.routingPosition),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  key: const Key('measurement_delete'),
                  style: compact,
                  onPressed: !state.saving && (state.points.isNotEmpty || state.busy) ? onDelete : null,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(t.routingDelete),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _distancePanel(BuildContext context, AppLocalizations t) {
    const ink = Color(0xFF212121), gray = Color(0xFF757575);
    const header = Color(0xFFCCCCCC), button = Color(0xFFD6D7D7);
    const text = TextStyle(
      fontSize: 14 / AppTextScaler.factor,
      color: ink,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    );
    final enabled = !state.busy && !state.saving;
    final distance = formatMeasurementDistance(state.totalDistanceMeters, units, languageCode: t.localeName);
    Widget action(String key, String tooltip, IconData icon, VoidCallback? callback) => SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        key: Key(key),
        tooltip: tooltip,
        onPressed: callback,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        icon: Icon(icon, size: 20, color: gray),
      ),
    );
    Widget command(String key, String label, IconData icon, VoidCallback? callback) => Expanded(
      child: SizedBox(
        height: 48,
        child: TextButton(
          key: Key(key),
          onPressed: callback,
          style:
              TextButton.styleFrom(
                foregroundColor: ink,
                disabledForegroundColor: gray,
                minimumSize: Size.zero,
                padding: EdgeInsets.zero,
                textStyle: text,
                shape: const RoundedRectangleBorder(),
              ).copyWith(
                backgroundBuilder: (context, states, child) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Material(
                    elevation: 2,
                    shadowColor: const Color(0x60000000),
                    color: states.contains(WidgetState.pressed) ? const Color(0xFFBFC0C0) : button,
                    borderRadius: BorderRadius.circular(1.5),
                    child: child,
                  ),
                ),
              ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Icon(icon, size: 20, color: callback == null ? gray : ink),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: Text(label.toUpperCase(), style: text, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ),
    );
    return Material(
      key: const Key('measurement_panel'),
      color: Colors.white,
      child: Padding(
        padding: EdgeInsets.only(bottom: SetPanel.bottomInset(context) + 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              elevation: 2,
              shadowColor: const Color(0x60000000),
              color: header,
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    const SizedBox(
                      width: 36,
                      child: Center(
                        child: MapToolIcon(tool: MapTool.measure, color: ink),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        state.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18 / AppTextScaler.factor,
                          fontStyle: FontStyle.italic,
                          color: ink,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    action('measurement_search', t.mapToolSearch, Icons.search, enabled ? onSearch : null),
                    action('measurement_help', t.measurementHelpTitle, Icons.help, onHelp),
                    const SizedBox(
                      height: 24,
                      child: VerticalDivider(width: 2, thickness: 1, color: Color(0xFFAAAAAA)),
                    ),
                    action(
                      'measurement_save',
                      t.measurementFinish,
                      Icons.check,
                      enabled ? (state.points.length >= 2 ? onSave : onClose) : null,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 30,
              child: Center(
                child: Text(
                  '${t.measurementPointCount(state.points.length)}\u00a0\u00a0\u00a0$distance',
                  key: const Key('measurement_summary'),
                  style: text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (state.busy || state.saving) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  command('measurement_position', t.routingPosition, Icons.add, enabled ? onPosition : null),
                  command(
                    'measurement_delete',
                    t.routingDelete,
                    Icons.delete,
                    enabled && state.points.isNotEmpty ? onDelete : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
