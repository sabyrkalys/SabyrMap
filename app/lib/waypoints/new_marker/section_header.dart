import 'package:flutter/material.dart';

import '../../theme/app_text_scaler.dart';

/// «— ЛОКАЛЬНЫЕ МЕТКИ»: a short line, then the section's name in capitals.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.label, this.referenceSpacing = false});

  static const Color lineColor = Color(0xFFBDBDBD);
  static const Color textColor = Color(0xFF757575);

  final String label;

  /// The map picker uses a 36.4 dp section row at the default system font size.
  final bool referenceSpacing;

  @override
  Widget build(BuildContext context) {
    if (referenceSpacing) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 20.4),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 14 / AppTextScaler.factor,
                    height: 1.46,
                    color: textColor,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Expanded(child: Divider(height: 1, thickness: 1, color: lineColor)),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const SizedBox(width: 24, child: Divider(height: 1, thickness: 1, color: lineColor)),
          const SizedBox(width: 8),
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 12, color: textColor, letterSpacing: 0.5)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1, thickness: 1, color: lineColor)),
        ],
      ),
    );
  }
}
