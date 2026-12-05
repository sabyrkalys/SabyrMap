import 'package:flutter/material.dart';

import '../../../theme/app_text_scaler.dart';
import '../../tools/map_tool_dialog.dart';

/// Native MapLibre currently only draws normal source-over compositing.
class LayerBlendingDialog extends StatelessWidget {
  const LayerBlendingDialog({super.key});

  static Future<void> show(BuildContext context) =>
      showMapToolDialog<void>(context, builder: (_) => const LayerBlendingDialog());

  @override
  Widget build(BuildContext context) => MapToolDialog(
    title: const Text('Режим смешивания слоёв'),
    maxHeightFactor: .9,
    titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
    contentPadding: EdgeInsets.zero,
    actionsPadding: const EdgeInsets.fromLTRB(12, 18, 12, 4),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, selected) in const [
          ('Нормальный (по умолчанию)', true),
          ('Замена светлым', false),
          ('Экран', false),
          ('Перекрытие', false),
          ('Умножение', false),
          ('Затемнение', false),
        ])
          Semantics(
            enabled: false,
            checked: selected,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
                child: Row(
                  children: [
                    Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_off,
                      size: 24,
                      color: const Color(0xFFBDBDBD),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 18 / AppTextScaler.factor,
                          height: 1.25,
                          letterSpacing: .2,
                          color: Color(0xFFBDBDBD),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'Функции в разработке',
            style: TextStyle(fontSize: 14 / AppTextScaler.factor, color: Color(0xFF757575)),
          ),
        ),
      ],
    ),
    actions: [MapToolDialog.action('ОТМЕНА', () => Navigator.pop(context))],
  );
}
