import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../explorer/landmark_file_dialog.dart';
import '../explorer/sheet_menu.dart';
import '../format_bytes.dart';
import '../map/screens/layer_details/layer_details_section.dart';

bool isWorkspacePicture(String path) =>
    const {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'}.contains(p.extension(path).toLowerCase());

class WorkspacePicture {
  const WorkspacePicture(this.path, this.stat);

  final String path;
  final FileStat stat;
  String get name => p.basename(path);
  String get date => DateFormat('dd.MM.yyyy HH:mm:ss').format(stat.modified);
  String get size => formatBytes(stat.size);

  static Future<List<WorkspacePicture>> readAll(Iterable<String> paths) async {
    final entries = await Future.wait(paths.map((path) async => WorkspacePicture(path, await File(path).stat())));
    return entries.where((entry) => entry.stat.type == FileSystemEntityType.file).toList();
  }
}

enum PictureSort {
  name('Имя (a–z)'),
  reverseName('Имя (z–a)'),
  date('Дата (1–9)'),
  reverseDate('Дата (9–1)'),
  size('Размер (1–9)'),
  reverseSize('Размер (9–1)');

  const PictureSort(this.label);
  final String label;

  int compare(WorkspacePicture a, WorkspacePicture b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    final result = switch (this) {
      name => byName,
      reverseName => -byName,
      date => a.stat.modified.compareTo(b.stat.modified),
      reverseDate => b.stat.modified.compareTo(a.stat.modified),
      size => a.stat.size.compareTo(b.stat.size),
      reverseSize => b.stat.size.compareTo(a.stat.size),
    };
    return result == 0 ? byName : result;
  }
}

class WorkspacePictures extends StatefulWidget {
  const WorkspacePictures({
    super.key,
    required this.pictures,
    required this.collapsible,
    required this.sort,
    required this.onSort,
    required this.onOpen,
    required this.onMenu,
  });

  final List<WorkspacePicture> pictures;
  final bool collapsible;
  final PictureSort sort;
  final ValueChanged<PictureSort> onSort;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onMenu;

  @override
  State<WorkspacePictures> createState() => _WorkspacePicturesState();
}

class _WorkspacePicturesState extends State<WorkspacePictures> {
  bool _expanded = true;

  Future<void> _chooseSort() async {
    final selected = await showLandmarkFileDialog<PictureSort>(
      context,
      (dialog) => LandmarkFileDialog(
        title: 'Сортировать по…',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in PictureSort.values)
              SheetMenuItem(
                label: option.label,
                icon: option == widget.sort ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: SheetMenuColors.accent,
                onTap: () => Navigator.pop(dialog, option),
              ),
          ],
        ),
        actions: [SheetMenuCancel(onPressed: () => Navigator.pop(dialog))],
      ),
    );
    if (mounted && selected != null) widget.onSort(selected);
  }

  @override
  Widget build(BuildContext context) {
    final entries = [...widget.pictures]..sort(widget.sort.compare);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: const Text('Изображения для привязки'),
          subtitle: Text('${entries.length} элем.'),
          onTap: widget.collapsible ? () => setState(() => _expanded = !_expanded) : null,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.collapsible)
                IconButton(
                  tooltip: _expanded ? 'Свернуть изображения' : 'Развернуть изображения',
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                ),
              IconButton(tooltip: 'Сортировать изображения', onPressed: _chooseSort, icon: const Icon(Icons.sort)),
            ],
          ),
        ),
        if (!widget.collapsible || _expanded)
          for (final picture in entries)
            ListTile(
              key: ValueKey('picture_${picture.path}'),
              title: Text(picture.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${picture.size} · ${picture.date}'),
              leading: IconButton(
                tooltip: 'Действия со снимком ${picture.name}',
                onPressed: () => widget.onMenu(picture.path),
                icon: const Icon(Icons.image_outlined),
              ),
              onTap: () => widget.onOpen(picture.path),
              onLongPress: () => widget.onMenu(picture.path),
            ),
      ],
    );
  }
}

Future<void> showWorkspacePictureDetails(BuildContext context, WorkspacePicture picture) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (routeContext) => Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Файл'),
            Text(picture.name, style: Theme.of(routeContext).textTheme.bodyMedium, maxLines: 1),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          children: [
            LayerDetailsSection(
              title: 'Файл',
              fields: [
                LayerDetailsFieldRow(label: 'Имя', value: picture.name),
                LayerDetailsFieldRow(label: 'Папка', value: p.dirname(picture.path)),
                LayerDetailsFieldRow(label: 'Размер', value: picture.size),
                LayerDetailsFieldRow(label: 'Дата', value: picture.date),
              ],
            ),
          ],
        ),
      ),
    ),
  ),
);
