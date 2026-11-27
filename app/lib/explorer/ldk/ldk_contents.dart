import 'package:flutter/material.dart';

import '../../landmarks/explorer/listing/landmark_item.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../landmarks/models/landmark_hierarchy.dart';
import '../descriptors/descriptor_registry.dart';
import '../details/landmark_description.dart';
import '../details/landmark_photo.dart';
import '../item_row.dart';
import '../landmark_list_icon.dart';

class LdkContents extends StatelessWidget {
  const LdkContents({
    super.key,
    required this.file,
    required this.folder,
    required this.types,
    required this.selected,
    required this.onOpen,
    required this.onMenu,
    required this.onSectionMenu,
    required this.descriptors,
  });

  final LdkFileObject file;
  final LandmarkTreeFolder folder;
  final Set<LandmarkType> types;
  final Set<int> selected;
  final void Function(int position, LandmarkTreeEntry entry) onOpen;
  final void Function(int position, LandmarkTreeEntry entry) onMenu;
  final DescriptorRegistry descriptors;
  final ValueChanged<LandmarkType> onSectionMenu;

  @override
  Widget build(BuildContext context) {
    final folders = <Widget>[];
    final items = <LandmarkType, List<Widget>>{};
    for (final (position, entry) in folder.children.indexed) {
      switch (entry) {
        case LandmarkTreeFolder():
          folders.add(_folder(entry, position));
        case LandmarkTreeItem(:final index):
          final object = file.objects.elementAtOrNull(index);
          if (object != null && types.contains(object.type)) {
            (items[object.type] ??= []).add(_item(entry, position, object));
          }
      }
    }
    return Column(
      key: const Key('ldk_contents'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...folders,
        for (final type in items.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        descriptors.of(type.key).sectionTitle,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Действия с разделом',
                      icon: const Icon(Icons.more_vert),
                      onPressed: () => onSectionMenu(type.key),
                    ),
                  ],
                ),
                Text('${type.value.length} элем.', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          ...type.value,
        ],
        if (folders.isEmpty && items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(folder.children.isEmpty ? 'В файле нет объектов' : 'Нет меток с выбранным фильтром'),
          ),
      ],
    );
  }

  Widget _item(LandmarkTreeItem entry, int position, LandmarkObject object) {
    final metadata = object.userMetadata;
    final photo = metadata.waypointPhoto;
    return ListTile(
      key: Key('details_object_${entry.index}'),
      selected: selected.contains(entry.index),
      dense: true,
      leading: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onMenu(position, entry),
        child: LandmarkListIcon(
          userIcon: metadata.userIcon,
          fallback: ItemRow.iconFor(object.type),
          color: Color((metadata.colorValue ?? LandmarkItem.defaultColor) | 0xFF000000),
        ),
      ),
      title: Text(metadata.name ?? ItemRow.kindOf(object.type)),
      trailing: photo != null && photo.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LandmarkPhoto(bytes: photo, width: 56, height: 56, fit: BoxFit.cover),
            )
          : null,
      subtitle: Text(
        landmarkDescription(metadata.description) ?? ItemRow.kindOf(object.type),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => onOpen(position, entry),
      onLongPress: () => onMenu(position, entry),
    );
  }

  Widget _folder(LandmarkTreeFolder child, int position) {
    final description = landmarkDescription(child.description);
    final folders = child.children.whereType<LandmarkTreeFolder>().length;
    final items = child.children.length - folders;
    return ListTile(
      leading: const Icon(Icons.folder_outlined),
      title: Text(child.name ?? 'Папка'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$folders пап. · $items файл.'),
          if (description != null) Text(description, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      onTap: () => onOpen(position, child),
      onLongPress: () => onMenu(position, child),
    );
  }
}
