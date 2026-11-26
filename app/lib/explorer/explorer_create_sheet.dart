import 'package:flutter/material.dart';

import '../waypoints/new_marker/marker_type.dart';
import '../waypoints/new_marker/marker_type_item.dart';
import '../waypoints/new_marker/new_marker_sheet.dart';
import '../waypoints/new_marker/section_header.dart';
import 'landmark_file_dialog.dart';
import 'sheet_menu.dart';

/// Что создаётся в папке, кроме меток с листа «Новая метка».
abstract final class ExplorerCreateIds {
  static const folder = 'folder';
  static const landmarkFile = 'landmark_file';
  static const import = 'import';
}

const _folderType = MarkerType(
  id: ExplorerCreateIds.folder,
  title: 'Папка',
  subtitle: 'Создать папку для меток.',
  icon: Icons.create_new_folder_outlined,
  category: MarkerCategory.local,
);

/// Пункты раздела «Папки и файлы».
const List<MarkerType> explorerFileTypes = [
  _folderType,
  MarkerType(
    id: ExplorerCreateIds.landmarkFile,
    title: 'Файл меток',
    subtitle: 'Создать файл меток .ldk: только имя, формат подставляется сам.',
    icon: Icons.note_add_outlined,
    category: MarkerCategory.local,
  ),
  MarkerType(
    id: ExplorerCreateIds.import,
    title: 'Импорт файла',
    subtitle: 'Добавить метки из файла GPX, KML, CSV или GeoJSON.',
    icon: Icons.file_download_outlined,
    category: MarkerCategory.local,
  ),
];

/// Лист «Создать» проводника в оформлении «Новой метки»: папки и файлы,
/// затем все виды локальных меток. Возвращает выбранный пункт.
Future<MarkerType?> showExplorerCreateSheet(BuildContext context) => showModalBottomSheet<MarkerType>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: NewMarkerSheet.background,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
  builder: (context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      key: const Key('explorer_create_sheet'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: Text('Создать', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
          ),
          const SectionHeader(label: 'Папки и файлы'),
          for (final type in explorerFileTypes)
            MarkerTypeItem(type: type, onTap: () => Navigator.of(context).pop(type)),
          const SectionHeader(label: 'Локальные метки'),
          for (final type in markerTypes.where((t) => t.category == MarkerCategory.local))
            MarkerTypeItem(type: type, onTap: () => Navigator.of(context).pop(type)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('explorer_create_cancel'),
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: NewMarkerSheet.cancelColor),
              child: const Text('ОТМЕНА', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Внутри файла меток создание добавляет объекты в открытый раздел.
Future<MarkerType?> showLdkCreateDialog(BuildContext context) => showLandmarkFileDialog<MarkerType>(
  context,
  (dialog) => LandmarkFileDialog(
    title: 'Создать',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final type in [_folderType, ...markerTypes.where((t) => t.category == MarkerCategory.local)])
          MarkerTypeItem(type: type, compact: true, onTap: () => Navigator.pop(dialog, type)),
      ],
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена'))],
  ),
);

/// Два шага создания папки в файловом проводнике.
Future<String?> showFolderCreation(BuildContext context) async {
  final create = await _showFolderCreateMenu(context);
  if (create != true || !context.mounted) return null;
  return showFolderNameDialog(context);
}

Future<bool?> _showFolderCreateMenu(BuildContext context) => showLandmarkFileDialog<bool>(
  context,
  (dialog) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    child: SizedBox(
      key: const Key('folder_create_menu'),
      width: MediaQuery.sizeOf(dialog).shortestSide * .86,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('Создать', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w500)),
            ),
            MarkerTypeItem(type: _folderType, compact: true, onTap: () => Navigator.pop(dialog, true)),
            SheetMenuCancel(onPressed: () => Navigator.pop(dialog)),
          ],
        ),
      ),
    ),
  ),
);

/// Пустая строка означает автоматическое имя, null — отмену.
Future<String?> showFolderNameDialog(BuildContext context) {
  final form = GlobalKey<FormState>();
  var name = '';
  return showLandmarkFileDialog<String>(context, (dialog) {
    void submit() {
      if (form.currentState?.validate() == true) Navigator.pop(dialog, name.trim());
    }

    const accent = SheetMenuColors.accent;
    final viewport = MediaQuery.sizeOf(dialog);
    final width = viewport.shortestSide * (viewport.width > viewport.height ? .83 : .75);
    return SafeArea(
      child: Dialog(
        constraints: BoxConstraints.tightFor(width: width),
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: SizedBox(
          key: const Key('folder_name_dialog'),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Папка',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w500, color: SheetMenuColors.text),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('new_folder_name'),
                    autofocus: true,
                    cursorColor: accent,
                    style: const TextStyle(color: SheetMenuColors.text),
                    textInputAction: TextInputAction.done,
                    onChanged: (value) => name = value,
                    onFieldSubmitted: (_) => submit(),
                    validator: (value) {
                      final input = (value ?? '').trim();
                      if (input == '.' || input == '..' || RegExp(r'[\\/:*?"<>|\x00-\x1F]').hasMatch(input)) {
                        return 'Недопустимое имя папки';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      labelText: 'Имя',
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      floatingLabelStyle: TextStyle(color: accent),
                      hintText: 'Необязательно',
                      hintStyle: TextStyle(color: SheetMenuColors.secondary),
                      contentPadding: EdgeInsets.symmetric(vertical: 6),
                      border: UnderlineInputBorder(),
                      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: accent, width: 2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 6,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: accent),
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('ОТМЕНА'),
                      ),
                      TextButton(
                        key: const Key('new_folder_ok'),
                        style: TextButton.styleFrom(foregroundColor: accent),
                        onPressed: submit,
                        child: const Text('OK'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  });
}
