import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../l10n/app_localizations.dart';
import '../../settings/settings_model.dart';
import '../../theme/app_text_scaler.dart';
import '../../widgets/quick_entrance.dart';
import 'copy_coordinates.dart';
import 'copy_feedback.dart';
import 'map_tool_dialog.dart';

Future<void> showCopyCoordinates(
  BuildContext context, {
  required LatLng point,
  required double zoom,
  required DisplaySettings display,
}) => showMapToolDialog<void>(
  context,
  builder: (context) => CopyCoordinatesDialog(
    entries: coordinateCopyEntries(
      point,
      zoom: zoom,
      display: display,
      labels: AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru')),
    ),
  ),
);

class CopyCoordinatesDialog extends StatefulWidget {
  const CopyCoordinatesDialog({super.key, required this.entries});
  final List<CoordinateCopyEntry> entries;

  @override
  State<CopyCoordinatesDialog> createState() => _CopyCoordinatesDialogState();
}

class _CopyCoordinatesDialogState extends State<CopyCoordinatesDialog> {
  late final _controllers = [for (final entry in widget.entries) TextEditingController(text: entry.value)];
  final _feedback = CopyFeedback();

  Future<void> _copy(TextEditingController controller) async {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: controller.text));
      message = t.copyElementCopied;
    } on PlatformException {
      message = t.copyClipboardFailed;
    }
    if (!mounted) return;
    await _feedback.show(context, message);
  }

  @override
  void dispose() {
    _feedback.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    return MapToolDialog(
      key: const Key('copy_coordinates_dialog'),
      title: Text(t.coordinatesGroup, style: const TextStyle(letterSpacing: 0)),
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      maxHeightFactor: .9,
      content: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.entries.length; i++) ...[
              if (i > 0 && widget.entries[i].id != 'preview') const SizedBox(height: 14),
              _row(widget.entries[i], _controllers[i], t),
            ],
          ],
        ),
      ),
      actions: [
        MapToolDialog.action(
          t.close.toUpperCase(),
          () => Navigator.pop(context),
          key: const Key('copy_coordinates_close'),
        ),
      ],
    );
  }

  Widget _row(CoordinateCopyEntry entry, TextEditingController controller, AppLocalizations t) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                entry.label,
                style: const TextStyle(color: MapToolDialog.accent, fontSize: 14 / AppTextScaler.factor, height: 1.4),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: TextField(
                  key: Key('copy_value_${entry.id}'),
                  controller: controller,
                  keyboardType: TextInputType.text,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 18 / AppTextScaler.factor,
                    height: 1.4,
                    color: MapToolDialog.ink,
                    letterSpacing: 0,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.fromLTRB(2, 8, 2, 9.8),
                    border: UnderlineInputBorder(),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF888888), width: .5)),
                    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: MapToolDialog.accent)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      SizedBox(
        width: 48,
        height: 73.6,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Tooltip(
            message: t.mapToolCopy,
            child: _CopyButton(key: Key('copy_button_${entry.id}'), onPressed: () => _copy(controller)),
          ),
        ),
      ),
    ],
  );
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Material(
    color: _pressed ? const Color(0xFFBFC1C1) : const Color(0xFFD6D8D8),
    elevation: _pressed ? 6 : 2,
    animationDuration: QuickEntrance.duration,
    borderRadius: BorderRadius.circular(2),
    child: InkWell(
      onHighlightChanged: (value) => setState(() => _pressed = value),
      onTap: widget.onPressed,
      child: const Center(child: Icon(Icons.content_paste, size: 24, color: MapToolDialog.ink)),
    ),
  );
}
