import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'settings_model.dart';

class ZoomControlsPreview extends StatefulWidget {
  const ZoomControlsPreview({super.key, required this.initial, required this.onApply});

  final ZoomControlSettings initial;
  final ValueChanged<ZoomControlSettings> onApply;

  @override
  State<ZoomControlsPreview> createState() => _ZoomControlsPreviewState();
}

class _ZoomControlsPreviewState extends State<ZoomControlsPreview> {
  late bool _buttons = widget.initial.buttons;
  late bool _slider = widget.initial.slider;
  late bool _volume = widget.initial.volume;
  late bool _snap = widget.initial.snap;
  late bool _holdDetail = widget.initial.holdDetail;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _option('buttons', t.zoomButtons, _buttons, (value) => setState(() => _buttons = value)),
              _option('slider', t.zoomSlider, _slider, (value) => setState(() => _slider = value)),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(8)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 16, color: colors.onPrimaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.zoomTapHint,
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.onPrimaryContainer),
                      ),
                    ),
                  ],
                ),
              ),
              _option('volume', t.zoomVolumeButtons, _volume, (value) => setState(() => _volume = value)),
              _option('snap', t.zoomSnap, _snap, (value) => setState(() => _snap = value)),
              _option('hold_detail', t.zoomHoldDetail, _holdDetail, (value) => setState(() => _holdDetail = value)),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => widget.onApply(
              ZoomControlSettings(
                buttons: _buttons,
                slider: _slider,
                volume: _volume,
                snap: _snap,
                holdDetail: _holdDetail,
              ),
            ),
            child: Text(t.okAction),
          ),
        ),
      ],
    );
  }

  Widget _option(String id, String label, bool value, ValueChanged<bool> onChanged) => CheckboxListTile(
    key: Key('zoom_preview_$id'),
    dense: true,
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: value,
    title: Text(label),
    onChanged: (value) {
      if (value != null) onChanged(value);
    },
  );
}
