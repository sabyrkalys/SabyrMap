import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../base/world_base_map.dart';
import '../../catalog/catalog_repository.dart';
import '../../models/map_models.dart';
import '../../services/tile_cache_stats.dart';
import '../../state/map_layers_controller.dart';
import '../layers_panel.dart';
import '../on_screen/layer_context_menu.dart';
import 'device_map_file_metadata.dart';
import 'layer_details_model.dart';
import 'layer_details_preview.dart';
import 'layer_details_section.dart';

/// «Детали слоя»: превью, ИНФОРМАЦИЯ, ПРОЕКЦИЯ и ФАЙЛЫ карты [sourceId]
/// (или всех ортофотопланов — [MapStateNotifier.orthophotosKey]).
class LayerDetailsScreen extends ConsumerWidget {
  const LayerDetailsScreen({
    super.key,
    required this.sourceId,
    this.groupTitle,
    this.layerMenuId,
    this.fromDevice = false,
    this.onBrowse,
    this.onSettings,
  });

  final String sourceId;

  /// Подзаголовок группы, как в «Доступных картах»; по умолчанию — имя поставщика.
  final String? groupTitle;

  /// Слой «Карт на экране», чьё меню открывает ⋮; null — без ⋮.
  final String? layerMenuId;
  final bool fromDevice;
  final VoidCallback? onBrowse;
  final VoidCallback? onSettings;

  static Future<void> show(
    BuildContext context,
    String sourceId, {
    String? groupTitle,
    String? layerMenuId,
    bool fromDevice = false,
    VoidCallback? onBrowse,
    VoidCallback? onSettings,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LayerDetailsScreen(
        sourceId: sourceId,
        groupTitle: groupTitle,
        layerMenuId: layerMenuId,
        fromDevice: fromDevice,
        onBrowse: onBrowse,
        onSettings: onSettings,
      ),
    ),
  );

  LayerDetailsModel? _model(
    List<MapProvider> providers,
    Map<String, LocalMapInfo> local,
    TileCacheStats cache,
    String? worldPath,
    DeviceMapFileMetadata? metadata,
  ) {
    if (sourceId == MapStateNotifier.worldKey) {
      final file = worldPath == null ? null : File(worldPath);
      return LayerDetailsModelBuilder.world(
        path: worldPath,
        sizeBytes: file != null && file.existsSync() ? file.lengthSync() : 0,
      );
    }
    if (sourceId == MapStateNotifier.orthophotosKey) {
      return LayerDetailsModelBuilder.orthophotos(
        sources: [
          for (final p in providers)
            if (p.id == CatalogRepository.orthophotoProviderId) ...p.sources,
        ],
        local: local,
      );
    }
    final entry = catalogIndex(providers)[sourceId];
    if (entry == null) return null;
    return LayerDetailsModelBuilder.fromSource(
      source: entry.source,
      provider: entry.provider,
      local: local[sourceId],
      cachedBytes: cache.bytesOf([sourceId]),
      groupTitle: groupTitle,
      fromDevice: fromDevice,
      metadata: metadata,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(catalogProvider).value ?? const <MapProvider>[];
    final local = ref.watch(localMapInfoProvider).value ?? const <String, LocalMapInfo>{};
    final cache = ref.watch(tileCacheStatsProvider).value ?? TileCacheStats.empty;
    final path = local[sourceId]?.path;
    final metadata = fromDevice && path != null
        ? ref.watch(deviceMapFileMetadataProvider((path: path, sourceId: sourceId))).value
        : null;
    final model = _model(providers, local, cache, ref.watch(worldBaseMapPathProvider).value, metadata);
    final layerMenuId = this.layerMenuId;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        automaticallyImplyLeading: false,
        leading: onBrowse == null
            ? null
            : IconButton(
                tooltip: 'Открыть меню папок',
                icon: const Icon(Icons.menu),
                onPressed: () {
                  Navigator.of(context).pop();
                  onBrowse!();
                },
              ),
        shape: const Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              model?.groupTitle ?? 'Карта',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Color(0xFF212121)),
            ),
            Text(
              model?.displayName ?? sourceId,
              key: const Key('details_subtitle'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Color(0xFF757575)),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('details_close'),
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
          if (onSettings != null)
            PopupMenuButton<bool>(
              tooltip: 'Ещё',
              onSelected: (_) => onSettings!(),
              itemBuilder: (_) => const [PopupMenuItem(value: true, child: Text('Настройки'))],
            ),
          if (layerMenuId != null)
            IconButton(
              key: const Key('details_menu'),
              icon: const Icon(Icons.more_vert),
              onPressed: () => LayerContextMenu.show(context, layerMenuId),
            ),
        ],
      ),
      body: model == null
          ? const Center(
              child: Text('Карта не найдена в каталоге', style: TextStyle(color: Color(0xFF757575))),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayerDetailsPreview(source: model.previewSource, fromDevice: fromDevice),
                  const SizedBox(height: 6),
                  LayerDetailsSection(
                    title: 'Информация',
                    fields: [
                      LayerDetailsFieldRow(label: 'Имя', value: model.info.name),
                      LayerDetailsFieldRow(label: 'Тип', value: model.info.type),
                      if (fromDevice && model.previewSource?.image != null) ...[
                        if (model.info.author case final author?) LayerDetailsFieldRow(label: 'Автор', value: author),
                        if (model.info.imageHref case final href?) LayerDetailsFieldRow(label: 'Источник', value: href),
                        if (model.info.binding case final binding?)
                          LayerDetailsFieldRow(label: 'Привязка', value: binding),
                      ] else
                        LayerDetailsFieldRow(
                          label: 'Добавить как слой',
                          value: model.info.canBeAddedAsLayer ? 'Да' : 'Нет',
                        ),
                    ],
                  ),
                  if (model.projection case final projection?)
                    LayerDetailsSection(
                      title: 'Проекция',
                      initiallyExpanded: !fromDevice,
                      fields: [
                        LayerDetailsFieldRow(label: 'Имя', value: projection.name),
                        LayerDetailsFieldRow(label: 'Id', value: projection.id),
                        LayerDetailsFieldRow(label: 'Геоид', value: projection.geoid),
                        if (projection.zooms.isNotEmpty)
                          LayerDetailsFieldRow(label: 'Масштабы', value: projection.zooms),
                        if (projection.coverage case final coverage?)
                          LayerDetailsFieldRow(label: 'Покрытие', value: coverage),
                      ],
                    ),
                  if (model.files case final files?)
                    LayerDetailsSection(
                      title: fromDevice && files.files.length == 1 ? 'Файл' : 'Файлы',
                      initiallyExpanded: !fromDevice,
                      fields: [
                        if (fromDevice)
                          for (final file in files.files) LayerDetailsFieldRow(label: 'Имя', value: file),
                        if (files.folder case final folder?) LayerDetailsFieldRow(label: 'Папка', value: folder),
                        if (!fromDevice)
                          for (final file in files.files) LayerDetailsFieldRow(label: 'Файл', value: file),
                        LayerDetailsFieldRow(label: 'Размер', value: files.size),
                        if (files.modified case final modified?)
                          LayerDetailsFieldRow(label: 'Дата изменения', value: modified),
                        if (files.version case final version?) LayerDetailsFieldRow(label: 'Версия', value: version),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}
