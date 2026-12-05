import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../home/home_nav_scope.dart';
import '../../../net/external_link.dart';
import '../../../theme/app_text_scaler.dart';
import 'layer_blending_dialog.dart';
import '../../catalog/catalog_repository.dart';
import '../../state/map_layers_controller.dart';
import '../layers_panel.dart';

const Color _accent = Color(0xFF009688);
const Color _ink = Color(0xFF333333);
const Color _secondary = Color(0xFF757575);

/// Непрозрачность одного слоя: слайдер 0–100 %, карта меняется сразу,
/// итог сохраняется, когда палец отпущен.
class LayerOpacitySheet extends ConsumerStatefulWidget {
  const LayerOpacitySheet({super.key, required this.sourceId});

  final String sourceId;

  static Future<void> show(BuildContext context, String sourceId) =>
      HomeNavScope.showMapAdjustment(context, (_) => LayerOpacitySheet(sourceId: sourceId));

  @override
  ConsumerState<LayerOpacitySheet> createState() => _LayerOpacitySheetState();
}

class _LayerOpacitySheetState extends ConsumerState<LayerOpacitySheet> {
  /// Значение, пока палец на слайдере.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mapLayersProvider);
    final id = widget.sourceId;
    final opacity = switch (id) {
      MapStateNotifier.orthophotosKey => state.orthophotoOpacity,
      MapStateNotifier.worldKey => state.worldOpacity,
      MapStateNotifier.mapKey => state.mapOpacity,
      _ => state.overlays.where((l) => l.sourceId == id).firstOrNull?.opacity,
    };
    final name = layerTitle(state, ref.watch(catalogProvider).value ?? const [], widget.sourceId);
    final notifier = ref.read(mapLayersProvider.notifier);
    Future<void> preview(double v) => switch (id) {
      MapStateNotifier.orthophotosKey => notifier.previewOrthophotoOpacity(v),
      MapStateNotifier.worldKey => notifier.previewWorldOpacity(v),
      MapStateNotifier.mapKey => notifier.previewMapOpacity(v),
      _ => notifier.previewOpacity(id, v),
    };
    Future<void> store(double v) => switch (id) {
      MapStateNotifier.orthophotosKey => notifier.setOrthophotoOpacity(v),
      MapStateNotifier.worldKey => notifier.setWorldOpacity(v),
      MapStateNotifier.mapKey => notifier.setMapOpacity(v),
      _ => notifier.setOpacity(id, v),
    };
    final value = (_dragging ?? opacity ?? 1.0) * 100;

    return Material(
      key: const Key('opacity_panel'),
      color: Colors.white,
      elevation: 2,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: const Color(0xFFCCCCCC),
              elevation: 2,
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    const SizedBox(width: 30, child: Icon(Icons.filter_none, size: 24, color: _ink)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Непрозрачность · $name',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18 / AppTextScaler.factor,
                          fontStyle: FontStyle.italic,
                          height: 1,
                          color: Color(0xFF212121),
                        ),
                      ),
                    ),
                    _button(
                      key: const Key('opacity_help'),
                      label: 'Помощь',
                      icon: Icons.help,
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        try {
                          await openExternalLink(
                            Uri.parse('https://www.alpinequest.net/en/help/v2/maps/on-demand-change'),
                          );
                        } on PlatformException {
                          messenger?.showSnackBar(const SnackBar(content: Text('Не удалось открыть справку')));
                        }
                      },
                    ),
                    _button(
                      key: const Key('opacity_blending'),
                      label: 'Режим смешивания слоёв',
                      icon: Icons.opacity,
                      onPressed: () => LayerBlendingDialog.show(context),
                    ),
                    const SizedBox(
                      height: 20,
                      child: VerticalDivider(width: 2, thickness: 1, color: Color(0xFFB0B0B0)),
                    ),
                    _button(
                      key: const Key('opacity_done'),
                      label: 'Закрыть',
                      icon: Icons.check,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 22,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Expanded(
                      child: Text(
                        '0\u202f%',
                        style: TextStyle(fontSize: 13 / AppTextScaler.factor, color: _secondary),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${value.round()}\u202f%',
                        key: const Key('opacity_value'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 18 / AppTextScaler.factor, color: Color(0xFF212121)),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        '100\u202f%',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 13 / AppTextScaler.factor, color: _secondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 18,
              child: SliderTheme(
                data: const SliderThemeData(
                  activeTrackColor: _accent,
                  inactiveTrackColor: Color(0xFFBDBDBD),
                  thumbColor: _accent,
                  trackHeight: 2,
                  thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
                  padding: EdgeInsets.symmetric(horizontal: 20),
                ),
                child: Slider(
                  key: const Key('opacity_slider'),
                  min: 0,
                  max: 100,
                  value: value.clamp(0, 100),
                  onChanged: opacity == null
                      ? null
                      : (v) {
                          setState(() => _dragging = v / 100);
                          runLayerChange(context, () => preview(v / 100));
                        },
                  onChangeEnd: opacity == null
                      ? null
                      : (v) => runLayerChange(context, () async {
                          await store(v / 100);
                          if (mounted) setState(() => _dragging = null);
                        }),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _button({required Key key, required String label, required IconData icon, required VoidCallback onPressed}) =>
      SizedBox(
        width: 36,
        height: 36,
        child: IconButton(
          key: key,
          tooltip: label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: Icon(icon, size: 24, color: Color(0xFF616161)),
          onPressed: onPressed,
        ),
      );
}
