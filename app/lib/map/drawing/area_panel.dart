import 'package:flutter/material.dart';

import '../../settings/settings_model.dart';
import '../../theme/app_text_scaler.dart';
import '../geo_utils.dart';

/// Freehand area controls use the existing edit-mode object and native map geometry.
class AreaPanel extends StatelessWidget {
  const AreaPanel({
    super.key,
    required this.count,
    required this.perimeter,
    required this.drawing,
    required this.onDrawingChanged,
    required this.onPosition,
    required this.onDelete,
    required this.onSearch,
    required this.onFinish,
    this.saving = false,
    this.newArea = true,
    this.name,
    this.units = const UnitSettings(),
  });

  final int count;
  final double perimeter;
  final bool drawing;
  final ValueChanged<bool> onDrawingChanged;
  final VoidCallback onPosition;
  final VoidCallback onDelete;
  final VoidCallback onSearch;
  final VoidCallback onFinish;
  final bool saving;
  final bool newArea;
  final String? name;
  final UnitSettings units;

  Widget _button(String key, IconData icon, String title, VoidCallback? action) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FilledButton.tonal(
        key: Key(key),
        onPressed: action,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFD8D8D8),
          foregroundColor: const Color(0xFF333333),
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 14 / AppTextScaler.factor, fontWeight: FontWeight.w400),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('area_panel'),
    color: Colors.white,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ColoredBox(
          color: const Color(0xFFD0D0D0),
          child: SizedBox(
            height: 36,
            child: Row(
              children: [
                const SizedBox(width: 6),
                const Icon(Icons.flag, size: 22, color: Color(0xFF333333)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    name == null || name!.trim().isEmpty ? 'Управление метками' : 'Управление метками · $name',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18 / AppTextScaler.factor,
                      fontStyle: FontStyle.italic,
                      color: Color(0xFF333333),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('area_panel_search'),
                  tooltip: 'Поиск по позициям',
                  onPressed: count == 0 ? null : onSearch,
                  icon: const Icon(Icons.search, size: 24),
                  padding: EdgeInsets.zero,
                ),
                const VerticalDivider(width: 1, indent: 8, endIndent: 8),
                IconButton(
                  key: const Key('area_panel_done'),
                  tooltip: 'Сохранить и закрыть',
                  onPressed: saving || count < 3 && (count > 0 || !newArea) ? null : onFinish,
                  icon: saving
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check, size: 24),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            '$count позиц.   ${formatDistance(perimeter, units)}',
            key: const Key('area_panel_count'),
            style: const TextStyle(fontSize: 14 / AppTextScaler.factor, color: Color(0xFF212121)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              _button(
                'area_panel_draw',
                drawing ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                'НАЧЕРТИТЬ',
                saving ? null : () => onDrawingChanged(!drawing),
              ),
              _button('area_panel_position', Icons.add, 'ПОЗИЦИЯ', saving ? null : onPosition),
              _button('area_panel_delete', Icons.delete, 'УДАЛИТЬ', saving || count == 0 ? null : onDelete),
            ],
          ),
        ),
      ],
    ),
  );
}
