import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../dialogs/confirm_dialog.dart';
import '../../../theme/app_text_scaler.dart';
import '../../catalog/catalog_repository.dart';
import '../../models/layer_look.dart';
import '../../services/layer_manager.dart';
import '../../state/map_layers_controller.dart';
import '../../tools/map_tool_dialog.dart';
import '../../transfer/map_file_transfer_flow.dart';
import '../compare/compare_mode_screen.dart';
import '../compare/compare_select_dialog.dart';
import '../layer_details/layer_details_screen.dart';
import '../layer_look/layer_color_screen.dart';
import '../layers_panel.dart';
import 'force_refresh_dialog.dart';
import 'layer_menu_dialog.dart';
import 'layer_opacity_sheet.dart';

/// Меню слоя «Карт на экране»: детали, порядок и вид слоя. Для базы
/// мира доступны только детали; выбранная карта обозначается [baseId].
class LayerContextMenu extends ConsumerWidget {
  const LayerContextMenu({super.key, required this.sourceId, this.fromPanel = false});

  /// Вместо id источника — базовая карта.
  static const String baseId = '';

  final String sourceId;

  /// Открыто из «Карт на экране»: экраны непрозрачности и цвета прячут
  /// панель, чтобы карта была видна, и возвращают её после.
  final bool fromPanel;

  static Future<void> show(BuildContext context, String sourceId, {bool fromPanel = false}) => showMapToolDialog<void>(
    context,
    builder: (_) => LayerContextMenu(sourceId: sourceId, fromPanel: fromPanel),
  );

  bool get _isBase => sourceId == baseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(mapLayersProvider);
    // Вид выбранной карты хранится под своим ключом, как у слоёв — под id.
    final lookId = sourceId == baseId ? MapStateNotifier.mapKey : sourceId;
    final look = ref.watch(layerLooksProvider)[lookId] ?? const LayerLook();
    final notifier = ref.read(mapLayersProvider.notifier);
    final providers = ref.watch(catalogProvider).value ?? const [];
    final realId = _isBase ? (state.baseSourceId ?? LayersPanel.defaultBaseId) : sourceId;
    // Карта убрана — в строке карты «Нет карты».
    final hasMap = (state.baseSourceId ?? LayersPanel.defaultBaseId) != LayerManager.noMapId;
    final noMap = _isBase && !hasMap;
    final name = layerName(providers, realId);
    final exchangePath = ref.watch(localMapInfoProvider).value?[realId]?.exchangePath;
    final source = LayerCatalog(providers).source(realId);
    final ids = state.overlays.map((l) => l.sourceId).toList(); // снизу вверх
    final onMap = ids.contains(sourceId);
    // Перемещаются слои, ортофотопланы и выбранная карта — общий список
    // сверху вниз.
    final hasOrthophotos = providers.any((p) => p.id == CatalogRepository.orthophotoProviderId);
    final stack = notifier.stack(hasOrthophotos: hasOrthophotos);
    final stackId = _isBase ? MapStateNotifier.mapKey : sourceId;
    final movable = stack.contains(stackId) && stack.length > 1;
    final isTop = movable && stack.first == stackId;
    // У слоя другим объектом считается и выбранная карта. Постоянная
    // база мира не убирается; выключенные ортофотопланы не считаем.
    final hasOthers =
        (_isBase ? ids.isNotEmpty : hasMap || ids.any((id) => id != sourceId)) ||
        (sourceId != MapStateNotifier.orthophotosKey && state.orthophotosOn);
    // Ортофотопланы: только вид (непрозрачность, цвет); убираются кнопкой.
    final isOrthophotos = sourceId == MapStateNotifier.orthophotosKey;
    // Встроенная карта мира: только детали.
    final isWorld = sourceId == MapStateNotifier.worldKey;
    final editable = !_isBase && onMap;
    final lookEditable = editable || isOrthophotos || (_isBase && hasMap);
    final navigator = Navigator.of(context);

    /// Закрывает меню и открывает под-шторку над тем же экраном.
    void openSheet(Future<void> Function(BuildContext context) open) {
      final under = navigator.context;
      navigator.pop();
      open(under);
    }

    /// Как [openSheet], но на время экрана прячет «Карты на экране».
    Future<void> openOverMap(Future<void> Function(BuildContext context) open) async {
      final under = navigator.context;
      // Меню — отдельное модальное окно: панель остаётся под ним.
      navigator.pop();
      if (!fromPanel) return open(under);
      navigator.pop();
      await open(under);
      if (under.mounted) await LayersPanel.show(under);
    }

    /// Оставляет выбранную строку и постоянную базу мира.
    Future<void> removeOthers() async {
      final underlyingContext = navigator.context;
      if (!await showConfirmDialog(context, title: 'Убрать остальные слои?')) return;
      if (!underlyingContext.mounted) return;
      navigator.pop();
      await runLayerChange(underlyingContext, () async {
        for (final id in ids.where((id) => id != sourceId)) {
          await notifier.removeOverlay(id);
        }
        if (!_isBase && hasMap) await notifier.removeMap();
        if (!isOrthophotos && state.orthophotosOn) await notifier.setOrthophotosOn(false);
      });
    }

    /// Выбор слоёв, затем режим сравнения поверх главной карты: шторки
    /// и экраны над ней закрываются.
    Future<void> startCompare() async {
      final container = ProviderScope.containerOf(context, listen: false);
      final under = navigator.context;
      navigator.pop();
      final ids = await CompareSelectDialog.show(under, sourceId);
      if (ids == null || !under.mounted) return;
      Navigator.of(under).popUntil((route) => route.isFirst);
      container.read(compareRequestProvider.notifier).start(ids);
    }

    Future<void> toggleForceRefresh() async {
      final on = !look.forceRefresh;
      if (on && !await ForceRefreshDialog.show(context)) return;
      await notifier.setLook(lookId, look.copyWith(forceRefresh: on));
      if (on) await notifier.refreshTiles();
    }

    return LayerMenuDialog(
      title: name,
      onCancel: () => navigator.pop(),
      children: [
        LayerMenuItem(
          key: const Key('layer_menu_details'),
          icon: Icons.find_in_page_outlined,
          color: LayerMenuColors.accent,
          label: 'Детали',
          onTap: noMap ? null : () => openSheet((c) => LayerDetailsScreen.show(c, realId, layerMenuId: sourceId)),
        ),
        if (!isWorld) ...[
          if (exchangePath != null && source != null)
            LayerMenuItem(
              key: const Key('layer_menu_export_file'),
              icon: Icons.file_upload_outlined,
              color: LayerMenuColors.accent,
              label: 'Экспортировать файл…',
              onTap: () => openSheet((c) => MapFileTransferFlow.exportFile(c, source, exchangePath)),
            ),
          // Сравнивают слои и карту между собой; одной карте сравнивать не с
          // чем — пункта нет, пока не добавлен ещё слой. Ортофотопланы —
          // группа территорий, а не один слой с адресом в каталоге — его нет
          // и здесь, хотя переставлять их теперь можно.
          if (movable && !isOrthophotos)
            LayerMenuItem(
              key: const Key('layer_menu_compare'),
              icon: Icons.compare,
              color: LayerMenuColors.accent,
              label: 'Сравнить…',
              onTap: startCompare,
            ),
          LayerMenuItem(
            key: const Key('layer_menu_force_refresh'),
            icon: look.forceRefresh ? Icons.check_box : Icons.check_box_outline_blank,
            color: LayerMenuColors.accent,
            label: 'Принудительное обновление сохранённых фрагментов карты (только эта сессия)',
            // Файлы на телефоне (ортофотопланы, базовая карта) обновлять неоткуда.
            onTap: editable || (_isBase && hasMap) ? toggleForceRefresh : null,
          ),
          const LayerMenuSection('Упорядочить'),
          LayerMenuItem(
            key: const Key('layer_menu_remove'),
            icon: Icons.close,
            color: LayerMenuColors.accent,
            label: 'Убрать',
            onTap: editable || (_isBase && !noMap)
                ? () {
                    navigator.pop();
                    runLayerChange(
                      context,
                      () async => _isBase ? await notifier.removeMap() : await notifier.removeOverlay(sourceId),
                    );
                  }
                : null,
          ),
          // Без других слоёв убирать и двигать нечего — пунктов нет.
          if (hasOthers)
            LayerMenuItem(
              key: const Key('layer_menu_remove_others'),
              icon: Icons.layers_clear,
              color: LayerMenuColors.accent,
              label: 'Убрать остальные',
              onTap: removeOthers,
            ),
          if (movable)
            LayerMenuItem(
              key: const Key('layer_menu_move_up'),
              // Верхний слой — только вниз, остальные — вверх.
              icon: isTop ? Icons.arrow_downward : Icons.arrow_upward,
              color: LayerMenuColors.accent,
              label: isTop ? 'Переместить вниз' : 'Переместить вверх',
              onTap: () {
                final order = List.of(stack);
                final i = order.indexOf(stackId);
                order
                  ..removeAt(i)
                  ..insert(isTop ? i + 1 : i - 1, stackId);
                runLayerChange(context, () => notifier.reorderStack(order));
              },
            ),
          const LayerMenuSection('Редактирование'),
          LayerMenuItem(
            key: const Key('layer_menu_opacity'),
            icon: Icons.filter_none,
            color: LayerMenuColors.edit,
            label: 'Непрозрачность',
            onTap: lookEditable || isWorld ? () => openOverMap((c) => LayerOpacitySheet.show(c, lookId)) : null,
          ),
          const Padding(
            key: Key('layer_menu_info'),
            padding: EdgeInsets.fromLTRB(36, 0, 6, 0),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 12, color: LayerMenuColors.info),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Для сохранения изменений создайте/обновите избранную карту или набор карт.',
                    style: TextStyle(
                      fontSize: 14 / AppTextScaler.factor,
                      letterSpacing: .2,
                      height: 1.25,
                      color: LayerMenuColors.info,
                    ),
                  ),
                ),
              ],
            ),
          ),
          LayerMenuItem(
            key: const Key('layer_menu_color'),
            icon: Icons.palette_outlined,
            color: LayerMenuColors.edit,
            label: 'Редактировать цвет',
            onTap: lookEditable ? () => openOverMap((c) => LayerColorScreen.show(c, lookId)) : null,
          ),
          // Эти операции пока не поддерживает действующий рендерер карты.
          // Модели настроек сами по себе не меняют изображение MapLibre.
          const LayerMenuItem(
            key: Key('layer_menu_erase'),
            icon: Icons.cleaning_services,
            color: LayerMenuColors.edit,
            label: 'Удалить цвет',
            onTap: null,
          ),
          const LayerMenuItem(
            key: Key('layer_menu_blending'),
            icon: Icons.opacity,
            color: LayerMenuColors.edit,
            label: 'Режим смешивания слоёв',
            onTap: null,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(56, 0, 8, 8),
            child: Text(
              'Функции в разработке',
              style: TextStyle(fontSize: 14 / AppTextScaler.factor, color: Color(0xFF757575)),
            ),
          ),
          LayerMenuItem(
            key: const Key('layer_menu_invert'),
            icon: look.color.inverted ? Icons.check_box : Icons.check_box_outline_blank,
            color: LayerMenuColors.edit,
            label: 'Инверсия цветов',
            onTap: lookEditable
                ? () => runLayerChange(
                    context,
                    () => notifier.setLook(
                      lookId,
                      look.copyWith(color: look.color.copyWith(inverted: !look.color.inverted)),
                    ),
                  )
                : null,
          ),
        ],
      ],
    );
  }
}
