import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../explorer/landmark_file_dialog.dart';
import '../../../explorer/sheet_menu.dart';
import '../../catalog/catalog_repository.dart';
import '../../models/map_models.dart';

final deviceMapDateProvider = FutureProvider.autoDispose.family<DateTime?, String>((ref, path) async {
  final stat = await File(path).stat();
  return stat.type == FileSystemEntityType.notFound ? null : stat.modified;
});

enum DeviceMapGroup {
  visible('Карты в пределах экрана'),
  outside('Карты за пределами экрана'),
  unknown('Карты с неизвестным покрытием');

  const DeviceMapGroup(this.label);
  final String label;
}

enum DeviceMapSort {
  coverage('Карты в пределах экрана'),
  zoomUp('Масштаб (1–9)'),
  zoomDown('Масштаб (9–1)'),
  nameUp('Имя (a–z)'),
  nameDown('Имя (z–a)'),
  dateUp('Дата (1–9)'),
  dateDown('Дата (9–1)'),
  sizeUp('Размер (1–9)'),
  sizeDown('Размер (9–1)');

  const DeviceMapSort(this.label);
  final String label;

  int compare(DeviceMapCardData a, DeviceMapCardData b) {
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    final primary = switch (this) {
      coverage => a.distance.compareTo(b.distance),
      zoomUp => _compareKnown(a.zoom, b.zoom),
      zoomDown => _compareKnown(a.zoom, b.zoom, descending: true),
      nameUp => name,
      nameDown => -name,
      dateUp => _compareKnown(a.modified, b.modified),
      dateDown => _compareKnown(a.modified, b.modified, descending: true),
      sizeUp => a.info.sizeBytes.compareTo(b.info.sizeBytes),
      sizeDown => b.info.sizeBytes.compareTo(a.info.sizeBytes),
    };
    return primary != 0 ? primary : name;
  }

  static int _compareKnown<T extends Comparable<T>>(T? a, T? b, {bool descending = false}) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return descending ? b.compareTo(a) : a.compareTo(b);
  }
}

class DeviceMapCardData {
  const DeviceMapCardData({
    required this.source,
    required this.info,
    required this.name,
    required this.group,
    this.bounds,
    this.zoom,
    this.modified,
    this.distance = double.infinity,
  });

  final MapSource source;
  final LocalMapInfo info;
  final String name;
  final DeviceMapGroup group;
  final List<double>? bounds;
  final int? zoom;
  final DateTime? modified;
  final double distance;
}

enum DeviceMapBatchAction { show, overlay }

Future<Object?> showDeviceMapSectionMenu(
  BuildContext context, {
  required DeviceMapSort selected,
  DeviceMapGroup? group,
  bool canAddLayers = false,
}) => showLandmarkFileDialog<Object>(
  context,
  (dialog) => LandmarkFileDialog(
    title: group?.label ?? 'Сортировать по…',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (group != null) ...[
          SheetMenuItem(
            icon: Icons.map_outlined,
            label: 'Показать все',
            color: SheetMenuColors.accent,
            onTap: () => Navigator.pop(dialog, DeviceMapBatchAction.show),
          ),
          SheetMenuItem(
            icon: Icons.layers_outlined,
            label: 'Добавить как слой все',
            color: SheetMenuColors.accent,
            onTap: canAddLayers ? () => Navigator.pop(dialog, DeviceMapBatchAction.overlay) : null,
          ),
          const SheetMenuSection('Сортировать по…'),
        ],
        for (final sort in DeviceMapSort.values)
          SheetMenuItem(
            key: Key('device_map_sort_${sort.name}'),
            icon: sort == selected ? Icons.radio_button_checked : Icons.radio_button_off,
            label: sort.label,
            color: SheetMenuColors.accent,
            onTap: () => Navigator.pop(dialog, sort),
          ),
      ],
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('ОТМЕНА'))],
  ),
);

class DeviceMapSection extends StatelessWidget {
  const DeviceMapSection({
    super.key,
    required this.folder,
    required this.group,
    required this.cards,
    required this.collapsible,
    required this.onSort,
    required this.onMenu,
  });

  final String folder;
  final DeviceMapGroup group;
  final List<Widget> cards;
  final bool collapsible;
  final VoidCallback onSort;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final title = Text(group.label.toUpperCase());
    final count = Text('${cards.length} элем.');
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: Key('my_maps_sort_${group.name}'),
          tooltip: 'Сортировать по…',
          icon: const Icon(Icons.sort),
          onPressed: onSort,
        ),
        IconButton(
          key: Key('my_maps_group_menu_${group.name}'),
          tooltip: 'Действия группы',
          icon: const Icon(Icons.more_vert),
          onPressed: onMenu,
        ),
      ],
    );
    if (collapsible) {
      return ExpansionTile(
        key: PageStorageKey((folder, group)),
        initiallyExpanded: true,
        title: title,
        subtitle: count,
        trailing: actions,
        children: cards,
      );
    }
    return Column(
      children: [
        ListTile(title: title, subtitle: count, trailing: actions),
        ...cards,
      ],
    );
  }
}
