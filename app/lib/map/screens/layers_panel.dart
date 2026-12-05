import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../home/home_nav_scope.dart';
import '../../widgets/quick_entrance.dart';
import '../base/world_base_map.dart';
import '../catalog/catalog_repository.dart';
import '../models/map_models.dart';
import '../services/layer_manager.dart';
import '../state/map_layers_controller.dart';
import 'on_screen/layer_context_menu.dart';
import 'on_screen/layer_opacity_sheet.dart';
import 'on_screen/on_screen_layer_row.dart';
import 'on_screen/on_screen_layers_header.dart';

/// Фон панели «Карты на экране» и её под-экранов.
const Color onScreenPanelBackground = Colors.white;

/// Все источники каталога по id, с их поставщиком.
Map<String, ({MapProvider provider, MapSource source})> catalogIndex(List<MapProvider> providers) => {
  for (final p in providers)
    for (final s in p.sources) s.id: (provider: p, source: s),
};

/// Имя слоя [id] для заголовков: карта каталога или «Ортофотопланы».
String layerName(List<MapProvider> providers, String id) => switch (id) {
  MapStateNotifier.orthophotosKey => 'Ортофотопланы',
  MapStateNotifier.worldKey => 'Базовая карта',
  LayerManager.noMapId => LayerManager.noMap.name,
  _ => catalogIndex(providers)[id]?.source.name ?? id,
};

/// Имя для заголовков экранов вида: у выбранной карты ([MapStateNotifier.mapKey]) —
/// её название.
String layerTitle(MapState state, List<MapProvider> providers, String id) =>
    layerName(providers, id == MapStateNotifier.mapKey ? state.baseSourceId ?? LayersPanel.defaultBaseId : id);

/// Выполняет изменение слоёв; отказ карты ([LayerException]) — SnackBar.
Future<void> runLayerChange(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await action();
  } on LayerException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// «Карты на экране»: наложенные слои сверху вниз (верхний слой карты —
/// первым) и базовая карта последней. Шторка поверх карты, чтобы
/// изменения были видны сразу.
class LayersPanel extends ConsumerWidget {
  const LayersPanel({super.key});

  /// Показывается, пока базовая карта не выбрана: карта стартует с неё.
  static const String defaultBaseId = CatalogRepository.defaultBaseSourceId;

  // Немодальная шторка над картой: меню над ней, карта под ней живая.
  static Future<void> show(BuildContext context) =>
      HomeNavScope.showSheet(context, (_) => const LayersPanel(), dockInLandscape: true, edgeToEdge: true);

  /// Панель прячется, пока открыта шторка непрозрачности (карта видна
  /// целиком), и возвращается, когда шторку закрыли.
  static Future<void> _openOpacity(BuildContext context, String sourceId) async {
    final navigator = Navigator.of(context);
    final under = navigator.context;
    navigator.pop();
    await LayerOpacitySheet.show(under, sourceId);
    if (under.mounted) await show(under);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(catalogProvider).value ?? const <MapProvider>[];
    final state = ref.watch(mapLayersProvider);
    final notifier = ref.read(mapLayersProvider.notifier);
    final index = catalogIndex(providers);
    final baseId = state.baseSourceId ?? defaultBaseId;
    final orthophotos = [
      for (final p in providers)
        if (p.id == CatalogRepository.orthophotoProviderId) ...p.sources,
    ];
    // Слои, ортофотопланы и карта сверху вниз; карта и ортофотопланы могут
    // стоять между слоями (и друг другом).
    final stack = notifier.stack(hasOrthophotos: orthophotos.isNotEmpty);
    final overlaysById = {for (final l in state.overlays) l.sourceId: l};

    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = MediaQuery.orientationOf(context) == Orientation.landscape && constraints.hasBoundedHeight;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: landscape ? constraints.maxHeight : MediaQuery.sizeOf(context).height * .6,
          ),
          child: QuickEntrance(
            child: Material(
              key: const Key('on_screen_layers_panel'),
              color: onScreenPanelBackground,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: landscape ? MainAxisSize.max : MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const OnScreenLayersHeader(),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(11.2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Порядок — ручкой ≡ (долгий тап по строке открывает меню).
                            // Слои, ортофотопланы и выбранная карта — один
                            // перетаскиваемый список (сверху вниз); «Базовая
                            // карта» (мировая подложка) стоит на своём месте, ниже.
                            ReorderableListView(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              onReorderItem: (oldIndex, newIndex) {
                                final order = List.of(stack);
                                order.insert(newIndex, order.removeAt(oldIndex));
                                runLayerChange(context, () => notifier.reorderStack(order));
                              },
                              children: [
                                for (final (i, id) in stack.indexed)
                                  if (id == MapStateNotifier.mapKey)
                                    OnScreenLayerBaseRow(
                                      key: const ValueKey(MapStateNotifier.mapKey),
                                      rowKey: const Key('layer_base_row'),
                                      menuKey: const Key('layer_menu_base'),
                                      dragIndex: i,
                                      title: layerName(providers, baseId),
                                      subtitle: opacityLabel(state.mapOpacity),
                                      source: index[baseId]?.source,
                                      visible: state.mapVisible,
                                      visibleKey: const Key('layer_base_visible'),
                                      onVisible: (v) => runLayerChange(context, () => notifier.setMapVisible(v)),
                                      onTap: () => _openOpacity(context, MapStateNotifier.mapKey),
                                      onOpacity: () => _openOpacity(context, MapStateNotifier.mapKey),
                                      opacityKey: const Key('layer_opacity_base'),
                                      onMenu: () =>
                                          LayerContextMenu.show(context, LayerContextMenu.baseId, fromPanel: true),
                                    )
                                  else if (id == MapStateNotifier.orthophotosKey)
                                    OnScreenLayerRow(
                                      key: const ValueKey(MapStateNotifier.orthophotosKey),
                                      index: i,
                                      layer: ActiveLayer(
                                        sourceId: MapStateNotifier.orthophotosKey,
                                        type: MapLayerType.overlay,
                                        opacity: state.orthophotoOpacity,
                                        visible: state.orthophotosOn,
                                        zIndex: 0,
                                      ),
                                      name: 'Ортофотопланы',
                                      source: orthophotos.first,
                                      onVisible: (v) => runLayerChange(context, () => notifier.setOrthophotosOn(v)),
                                      onOpacity: () => _openOpacity(context, MapStateNotifier.orthophotosKey),
                                      onMenu: () => LayerContextMenu.show(
                                        context,
                                        MapStateNotifier.orthophotosKey,
                                        fromPanel: true,
                                      ),
                                    )
                                  else if (overlaysById[id] case final layer?)
                                    OnScreenLayerRow(
                                      key: ValueKey(id),
                                      index: i,
                                      layer: layer,
                                      name: index[id]?.source.name ?? id,
                                      source: index[id]?.source,
                                      onVisible: (v) => runLayerChange(context, () => notifier.setVisibility(id, v)),
                                      onOpacity: () => _openOpacity(context, id),
                                      onMenu: () => LayerContextMenu.show(context, id, fromPanel: true),
                                    ),
                              ],
                            ),
                            // Встроенная карта мира под всеми: видна, где у карты нет тайлов.
                            OnScreenLayerBaseRow(
                              rowKey: const Key('layer_world_row'),
                              bottomGap: 0,
                              menuKey: const Key('layer_menu_world'),
                              title: 'Базовая карта',
                              subtitle: opacityLabel(state.worldOpacity),
                              image: const AssetImage(WorldBaseMap.preview),
                              onTap: () => _openOpacity(context, MapStateNotifier.worldKey),
                              onMenu: () => LayerContextMenu.show(context, MapStateNotifier.worldKey, fromPanel: true),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
