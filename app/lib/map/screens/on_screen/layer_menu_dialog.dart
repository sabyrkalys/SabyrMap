import 'package:flutter/material.dart';

import '../../../theme/app_text_scaler.dart';
import '../../tools/map_tool_dialog.dart';

abstract final class LayerMenuColors {
  static const accent = Color(0xFF258F93);
  static const edit = Color(0xFF962525);
  static const info = Color(0xFF40AEFF);
  static const disabled = Color(0xFFBDBDBD);
}

/// Меню слоя открывается по центру в обеих ориентациях. Заголовок и
/// отмена остаются доступны, длинный список прокручивается между ними.
class LayerMenuDialog extends StatelessWidget {
  const LayerMenuDialog({super.key, required this.title, required this.children, required this.onCancel});

  final String title;
  final List<Widget> children;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => MapToolDialog(
    title: Text(title),
    maxHeightFactor: .9,
    titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
    contentPadding: EdgeInsets.zero,
    actionsPadding: const EdgeInsets.fromLTRB(12, 18, 12, 4),
    content: Column(mainAxisSize: MainAxisSize.min, children: children),
    actions: [MapToolDialog.action('ОТМЕНА', onCancel, key: const Key('layer_menu_cancel'))],
  );
}

class LayerMenuItem extends StatelessWidget {
  const LayerMenuItem({super.key, required this.icon, required this.color, required this.label, required this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
        child: Row(
          children: [
            Icon(icon, size: 24, color: onTap == null ? LayerMenuColors.disabled : color),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 18 / AppTextScaler.factor,
                  height: 1.25,
                  letterSpacing: .2,
                  color: onTap == null ? LayerMenuColors.disabled : MapToolDialog.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class LayerMenuSection extends StatelessWidget {
  const LayerMenuSection(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      children: [
        const SizedBox(width: 8),
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 14 / AppTextScaler.factor, color: Color(0xFF757575), letterSpacing: .1),
        ),
        const SizedBox(width: 6),
        const Expanded(child: Divider(color: Color(0xFFDDDDDD), height: 1)),
      ],
    ),
  );
}
