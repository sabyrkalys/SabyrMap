import 'package:flutter/material.dart';

import '../explorer/landmark_file_dialog.dart';
import '../explorer/sheet_menu.dart';

enum MediaEntryAction {
  browse,
  bookmark,
  show,
  addOverlay,
  remove,
  importFile,
  calibrate,
  openWith,
  details,
  copy,
  cut,
  rename,
  delete,
}

Future<MediaEntryAction?> showMediaEntryMenu(
  BuildContext context, {
  required String name,
  required bool folder,
  required bool editable,
  bool map = false,
  bool picture = false,
  bool active = false,
  bool canAddOverlay = false,
  bool canImport = true,
}) => showLandmarkFileDialog<MediaEntryAction>(
  context,
  (_) => MediaEntryMenu(
    name: name,
    folder: folder,
    editable: editable,
    map: map,
    picture: picture,
    active: active,
    canAddOverlay: canAddOverlay,
    canImport: canImport,
  ),
);

class MediaEntryMenu extends StatelessWidget {
  const MediaEntryMenu({
    super.key,
    required this.name,
    required this.folder,
    required this.editable,
    this.map = false,
    this.picture = false,
    this.active = false,
    this.canAddOverlay = false,
    this.canImport = true,
  });

  final String name;
  final bool folder;
  final bool editable;
  final bool map;
  final bool picture;
  final bool active;
  final bool canAddOverlay;
  final bool canImport;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    Widget item(MediaEntryAction action, String label, IconData icon, Color color, {bool enabled = true}) =>
        SheetMenuItem(
          key: Key('media_entry_${action.name}'),
          icon: icon,
          color: color,
          label: label,
          onTap: enabled ? () => Navigator.pop(context, action) : null,
        );
    return SafeArea(
      child: Center(
        child: Material(
          key: const Key('media_entry_menu'),
          color: Colors.white,
          elevation: 8,
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: size.shortestSide * .85625, maxHeight: size.height * .92),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(name, style: const TextStyle(fontSize: 22)),
                  ),
                  if (folder) ...[
                    item(MediaEntryAction.browse, 'Обзор', Icons.folder_open_outlined, SheetMenuColors.accent),
                    item(MediaEntryAction.bookmark, 'Закладка', Icons.bookmark_add_outlined, SheetMenuColors.accent),
                  ] else if (picture) ...[
                    item(
                      MediaEntryAction.calibrate,
                      'Привязать',
                      Icons.add_location_alt_outlined,
                      SheetMenuColors.accent,
                    ),
                    item(MediaEntryAction.openWith, 'Открыть с помощью…', Icons.open_in_new, SheetMenuColors.accent),
                  ] else ...[
                    if (map)
                      item(
                        active ? MediaEntryAction.remove : MediaEntryAction.show,
                        active ? 'Убрать' : 'Показать',
                        Icons.map_outlined,
                        SheetMenuColors.accent,
                      ),
                    if (map && !active && canAddOverlay)
                      item(
                        MediaEntryAction.addOverlay,
                        'Добавить как слой',
                        Icons.layers_outlined,
                        SheetMenuColors.accent,
                      ),
                    if (canImport)
                      item(
                        MediaEntryAction.importFile,
                        'Импортировать',
                        Icons.file_download_outlined,
                        SheetMenuColors.accent,
                      ),
                  ],
                  item(MediaEntryAction.details, 'Детали', Icons.info_outline, SheetMenuColors.accent),
                  const SheetMenuSection('Буфер обмена'),
                  item(MediaEntryAction.copy, 'Копировать', Icons.content_copy, SheetMenuColors.clipboard),
                  item(
                    MediaEntryAction.cut,
                    'Вырезать',
                    Icons.content_cut,
                    SheetMenuColors.clipboard,
                    enabled: editable,
                  ),
                  const SheetMenuSection('Редактирование'),
                  if (folder)
                    item(
                      MediaEntryAction.rename,
                      'Переименовать',
                      Icons.drive_file_rename_outline,
                      SheetMenuColors.edit,
                      enabled: editable,
                    ),
                  item(
                    MediaEntryAction.delete,
                    'Удалить',
                    Icons.delete_outline,
                    SheetMenuColors.edit,
                    enabled: editable,
                  ),
                  SheetMenuCancel(onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
