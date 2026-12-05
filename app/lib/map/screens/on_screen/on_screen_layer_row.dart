import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/app_text_scaler.dart';
import '../../models/map_models.dart';
import '../../services/map_previews.dart';

const _ink = Color(0xFF212121);
const _titleStyle = TextStyle(fontSize: 18 / AppTextScaler.factor, height: 31.2 / 18, color: _ink, letterSpacing: .9);
const _subtitleStyle = TextStyle(
  fontSize: 12 / AppTextScaler.factor,
  height: 21.6 / 12,
  color: _ink,
  letterSpacing: .6,
);

class LayerRowBackground extends ConsumerWidget {
  const LayerRowBackground({super.key, required this.source, this.image, required this.child, this.bottomGap = gap});
  final ImageProvider? image;
  static const previewOpacity = .35;
  static const gap = 14.4;
  final double bottomGap;
  final MapSource? source;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = this.source;
    final preview = source == null ? null : ref.watch(mapPreviewProvider(source)).value;
    final asset = source?.thumbnailAsset;
    final image = this.image ?? (preview != null ? FileImage(preview) : (asset != null ? AssetImage(asset) : null));
    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Material(
        color: Colors.white,
        elevation: 2,
        borderRadius: BorderRadius.zero,
        child: Ink(
          decoration: image == null
              ? null
              : BoxDecoration(
                  image: DecorationImage(image: image, fit: BoxFit.cover, opacity: previewOpacity, onError: (_, _) {}),
                ),
          child: child,
        ),
      ),
    );
  }
}

String opacityLabel(double opacity) => '${(opacity * 100).round()}\u202f% непрозрачн.';

class OnScreenLayerRow extends StatelessWidget {
  const OnScreenLayerRow({
    super.key,
    this.index,
    required this.layer,
    required this.name,
    this.source,
    required this.onVisible,
    required this.onOpacity,
    required this.onMenu,
  });
  final int? index;
  final ActiveLayer layer;
  final String name;
  final MapSource? source;
  final ValueChanged<bool> onVisible;
  final VoidCallback onOpacity, onMenu;

  @override
  Widget build(BuildContext context) => LayerRowBackground(
    source: source,
    child: _LayerRow(
      title: name,
      subtitle: opacityLabel(layer.opacity),
      dragIndex: index,
      dragKey: Key('layer_drag_${layer.sourceId}'),
      visible: layer.visible,
      visibleKey: Key('layer_visible_${layer.sourceId}'),
      onVisible: onVisible,
      onTap: onOpacity,
      onMenu: onMenu,
      menuKey: Key('layer_menu_${layer.sourceId}'),
      onOpacity: onOpacity,
      opacityKey: Key('layer_opacity_${layer.sourceId}'),
    ),
  );
}

class OnScreenLayerBaseRow extends StatelessWidget {
  const OnScreenLayerBaseRow({
    super.key,
    required this.rowKey,
    required this.menuKey,
    required this.title,
    required this.subtitle,
    this.source,
    this.image,
    this.visible,
    this.visibleKey,
    this.onVisible,
    this.dragIndex,
    required this.onTap,
    required this.onMenu,
    this.onOpacity,
    this.opacityKey,
    this.bottomGap = LayerRowBackground.gap,
  });
  final ImageProvider? image;
  final bool? visible;
  final Key? visibleKey;
  final int? dragIndex;
  final ValueChanged<bool>? onVisible;
  final Key rowKey, menuKey;
  final String title, subtitle;
  final MapSource? source;
  final VoidCallback onTap, onMenu;
  final VoidCallback? onOpacity;
  final Key? opacityKey;
  final double bottomGap;

  @override
  Widget build(BuildContext context) => LayerRowBackground(
    key: rowKey,
    source: source,
    image: image,
    bottomGap: bottomGap,
    child: _LayerRow(
      title: title,
      subtitle: subtitle,
      visible: visible,
      visibleKey: visibleKey,
      onVisible: onVisible,
      dragIndex: dragIndex,
      dragKey: Key('${(rowKey as ValueKey<String>).value}_drag'),
      onTap: onTap,
      onMenu: onMenu,
      menuKey: menuKey,
      onOpacity: onOpacity,
      opacityKey: opacityKey,
    ),
  );
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({
    required this.title,
    required this.subtitle,
    required this.menuKey,
    required this.onTap,
    required this.onMenu,
    this.visible,
    this.visibleKey,
    this.onVisible,
    this.dragIndex,
    this.dragKey,
    this.onOpacity,
    this.opacityKey,
  });
  final String title, subtitle;
  final Key menuKey;
  final VoidCallback onTap, onMenu;
  final bool? visible;
  final Key? visibleKey, dragKey, opacityKey;
  final ValueChanged<bool>? onVisible;
  final int? dragIndex;
  final VoidCallback? onOpacity;

  @override
  Widget build(BuildContext context) {
    Widget eye = visible == null
        ? const SizedBox(width: 40)
        : _button(
            key: visibleKey,
            icon: visible! ? Icons.visibility : Icons.visibility_off,
            onPressed: () => onVisible?.call(!visible!),
          );
    if (dragIndex case final index?) {
      // Preserve direct reordering without adding a separate grip to the card.
      eye = ReorderableDragStartListener(key: dragKey, index: index, child: eye);
    }
    return InkWell(
      onTap: onTap,
      onLongPress: onMenu,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52.8),
        child: Row(
          children: [
            eye,
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Match the native TextView's font padding without changing
                  // the card's measured height or the user's accessibility scale.
                  Transform.translate(
                    offset: const Offset(0, 3.2),
                    child: Text(
                      title,
                      style: _titleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(0, -2),
                    child: Text(
                      subtitle,
                      style: _subtitleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
            if (onOpacity != null)
              _button(key: opacityKey, icon: Icons.filter_none, onPressed: onOpacity!, tooltip: 'Непрозрачность'),
            _button(key: menuKey, icon: Icons.more_vert, onPressed: onMenu),
          ],
        ),
      ),
    );
  }

  Widget _button({Key? key, required IconData icon, required VoidCallback onPressed, String? tooltip}) => SizedBox(
    width: 40,
    height: 52.8,
    child: IconButton(
      key: key,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 52.8),
      icon: Icon(icon, size: 24, color: _ink),
      onPressed: onPressed,
    ),
  );
}
