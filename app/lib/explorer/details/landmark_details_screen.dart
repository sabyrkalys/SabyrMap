import 'dart:io';

import 'package:app/landmarks/composite/statistics/composite_statistics.dart';
import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/formats/kml/kml_serializer.dart';
import 'package:app/landmarks/repository/file_naming.dart';
import 'package:app/share/landmark_documents.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/explorer/listing/landmark_item_reader.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/landmark_services_provider.dart';
import '../../map/map_focus.dart';
import '../../home/home_nav_scope.dart';
import '../../settings/settings_screen.dart';
import '../context_menu_sheet.dart';
import '../descriptors/context_menu_action.dart';
import '../descriptors/context_menu_section.dart';
import '../descriptors/detail_section.dart';
import '../descriptors/detail_field.dart';
import '../dialogs/color_picker_sheet.dart';
import '../dialogs/landmark_properties_dialog.dart';
import '../../map/drawing/shape_dialogs.dart';
import '../../map/drawing/drawing_actions.dart';
import '../export/landmark_export_flow.dart';
import '../../dialogs/confirm_dialog.dart';
import '../../landmarks/drafts/metadata_patch.dart';
import '../item_menu/item_menu_entries.dart';
import '../ldk/ldk_contents.dart';
import '../ldk/ldk_create_contents.dart';
import '../ldk/ldk_editor.dart';
import '../../settings/settings_service.dart';
import '../descriptors/descriptor_registry.dart';
import '../descriptors/detail_data.dart';
import '../item_menu/item_context_menu.dart';
import '../item_row.dart';
import '../landmark_list_icon.dart';
import '../item_menu/item_hooks.dart';
import 'landmark_details_actions_bar.dart';
import 'landmark_details_app_bar.dart';
import 'landmark_details_body.dart';
import 'landmark_details_section.dart';
import 'landmark_description.dart';
import 'landmark_geometry.dart';
import 'map_landmark_preview.dart';

/// Детализация метки любого типа: секции строятся из дескриптора типа.
class LandmarkDetailsScreen extends ConsumerStatefulWidget {
  const LandmarkDetailsScreen({super.key, required this.path});

  /// Абсолютный путь к файлу метки.
  final String path;

  List<int> get _address => const [];
  _LdkSession? get _session => null;

  /// Открывает детализацию. true — пользователь нажал ☰: проводнику
  /// открыть боковую панель.
  static Future<bool> open(BuildContext context, String path) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LandmarkDetailsScreen(path: path))) ??
      false;

  @override
  ConsumerState<LandmarkDetailsScreen> createState() => _LandmarkDetailsScreenState();
}

class _LdkChild extends LandmarkDetailsScreen {
  const _LdkChild({required super.path, required List<int> address, required _LdkSession session})
    : _address = address,
      _session = session;

  @override
  final List<int> _address;
  @override
  final _LdkSession _session;
}

class _LdkSession extends ChangeNotifier {
  final types = <LandmarkType>{...LandmarkType.values};
  final selected = <int>{};
  final addresses = <List<int>>{};
  ({LandmarkTreeEntry entry, Map<int, LandmarkObject> objects, List<int>? cut, LdkFileObject source})? clipboard;

  void afterRemoval(List<int> removed) {
    if (removed.isEmpty) return;
    final level = removed.length - 1;
    for (final address in addresses) {
      if (address.length <= level || address[level] <= removed.last) continue;
      if (removed.take(level).indexed.every((part) => address[part.$1] == part.$2)) address[level]--;
    }
  }

  void change(VoidCallback callback) {
    callback();
    notifyListeners();
  }
}

class _LandmarkDetailsScreenState extends ConsumerState<LandmarkDetailsScreen> {
  late final LandmarkServices _services = ref.read(landmarkServicesProvider);
  late final LandmarkItemReader _reader = LandmarkItemReader(_services.storage);
  late String _path = widget.path;
  LandmarkDetailsData? _data;
  LdkFileObject? _file;
  late final _session = widget._session ?? _LdkSession();
  late final _address = [...widget._address];
  bool get _branch => _address.isNotEmpty && LandmarkItem.nestedIndexOf(_path) == null;
  String get _filePath => LandmarkItem.fileOf(_path);
  bool _missing = false;
  int _readSequence = 0;
  LandmarkObject? _previewObject;
  Future<MapLandmarkPreview?>? _preview;

  @override
  void initState() {
    super.initState();
    _services.explorerController.addListener(_reload);
    _session.addListener(_onDisplay);
    _session.addresses.add(_address);
    _services.displayRegistry.addListener(_onDisplay);
    _services.onScreen.addListener(_onDisplay);
    _reload();
  }

  @override
  void dispose() {
    _services.explorerController.removeListener(_reload);
    _session.removeListener(_onDisplay);
    _session.addresses.remove(_address);
    if (widget._session == null) _session.dispose();
    _services.displayRegistry.removeListener(_onDisplay);
    _services.onScreen.removeListener(_onDisplay);
    super.dispose();
  }

  void _onDisplay() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() async {
    final sequence = ++_readSequence;
    final path = _path;
    final index = LandmarkItem.nestedIndexOf(path);
    final parent = LandmarkItem.fileOf(path);
    final header = await _reader.read(parent);
    LandmarkObject? object;
    LandmarkItem? item = header;
    LdkFileObject? ldk;
    CompositeStatistics? stats;
    if (header != null) {
      try {
        final content = (await _services.repository.load(parent)).content;
        if (content is LdkFileObject) ldk = content;
        object = index == null ? content : ldk?.objects.elementAtOrNull(index);
        if (index != null) item = object == null ? null : _nestedItem(header, parent, index, object);
        if (object != null && object is! LdkFileObject) stats = _services.calculator.forObject(object);
      } on Exception {
        object = null;
        if (index != null) item = null;
      }
    }
    if (!mounted || sequence != _readSequence || path != _path) return;
    if (object is WaypointObject && object != _previewObject) {
      _previewObject = object;
      _preview = renderLandmarkPreview(
        ProviderScope.containerOf(context, listen: false),
        object,
        object.userMetadata.colorValue ?? LandmarkItem.defaultColor,
        pointZoom: 8,
        drawPoint: false,
      );
    }
    setState(() {
      _file = ldk;
      _missing = item == null;
      _data = item == null
          ? null
          : LandmarkDetailsData(
              item: item,
              object: object,
              stats: stats,
              folder: ref.read(markerGroupFoldersProvider).display(p.dirname(LandmarkItem.fileOf(path))),
              sizeBytes: index == null ? item.fileSizeBytes : null,
              modified: index == null ? item.fileModifiedAt : null,
            );
    });
  }

  void _renamed(String path) {
    _path = path;
    _reload();
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Камера карты — на середину объекта; экран карты становится видимым.
  void _center() {
    final center = LandmarkGeometry.centerOf(_data?.object);
    if (center == null) return _snack('У объекта нет координат');
    ref.read(mapFocusProvider.notifier).focus(LatLng(center.latitude, center.longitude));
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  LandmarkItem _nestedItem(LandmarkItem parent, String path, int index, LandmarkObject object) {
    final point = LandmarkItemReader.pointOf(object);
    return LandmarkItemReader.itemOf(
      LandmarkItem.nestedPath(path, index),
      object.type,
      technical: object.technicalMetadata,
      user: object.userMetadata,
      latitude: point?.latitude,
      longitude: point?.longitude,
      fileSizeBytes: parent.fileSizeBytes,
      fileModifiedAt: parent.fileModifiedAt,
    );
  }

  Iterable<int> _indexes(LandmarkTreeEntry entry, LdkFileObject file) =>
      ldkIndexes(entry).where((index) => index < file.objects.length).toSet();

  String _objectPath(int index) => LandmarkItem.nestedPath(_filePath, index);

  bool _visible(LdkFileObject file, LandmarkTreeEntry entry) =>
      _services.onScreen.isVisible(_filePath) &&
      _indexes(entry, file).any((index) => _services.onScreen.isVisible(_objectPath(index)));

  void _setVisible(LdkFileObject file, LandmarkTreeEntry entry, bool visible, {bool wholeFile = false}) {
    final paths = _indexes(entry, file).map(_objectPath).toSet();
    if (paths.isEmpty) return;
    final screen = _services.onScreen;
    if (visible) {
      if (!wholeFile && !screen.isVisible(_filePath)) {
        screen.hideAll([
          for (final (index, _) in file.objects.indexed)
            if (!paths.contains(_objectPath(index))) _objectPath(index),
        ]);
      }
      screen.showAll([_filePath, ...paths]);
      _services.displayRegistry.display(_filePath);
    } else if (wholeFile) {
      screen.hide(_filePath);
      _services.displayRegistry.undisplay(_filePath);
    } else {
      screen.hideAll(paths);
    }
  }

  void _focusEntry(LdkFileObject file, LandmarkTreeEntry entry, {bool wholeFile = false}) {
    final objects = _indexes(entry, file).map((index) => file.objects[index]);
    final bounds = LandmarkGeometry.boundsOf(LdkFileObject(objects: objects.toList()));
    if (bounds == null) return;
    if (!_visible(file, entry)) _setVisible(file, entry, true, wholeFile: wholeFile);
    final (south, west, north, east) = bounds;
    ref.read(mapFocusProvider.notifier).focus(LatLng((south + north) / 2, (west + east) / 2));
    HomeNavScope.current?.closeMenu?.call();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
      await _reload();
    } on Exception catch (e) {
      if (mounted) _snack('Не удалось выполнить действие. $e');
    }
  }

  Future<void> _openEntry(List<int> address, LandmarkTreeEntry entry) async {
    final path = entry is LandmarkTreeItem ? _objectPath(entry.index) : _filePath;
    final openDrawer = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _LdkChild(path: path, address: address, session: _session),
      ),
    );
    if (!mounted) return;
    if (openDrawer == true) {
      Navigator.pop(context, true);
    } else {
      await _reload();
    }
  }

  Future<void> _showFilter(BuildContext context) async {
    final descriptors = ref.read(descriptorRegistryProvider).all.where((d) => d.type != LandmarkType.ldkFile);
    await showDialog<void>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: _session,
        builder: (_, _) => AlertDialog(
          title: const Text('Фильтр'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final d in descriptors)
                CheckboxListTile(
                  title: Text(d.sectionTitle),
                  value: _session.types.contains(d.type),
                  onChanged: (checked) => _session.change(() {
                    checked == true ? _session.types.add(d.type) : _session.types.remove(d.type);
                  }),
                ),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Готово'))],
        ),
      ),
    );
  }

  List<PopupMenuEntry<String>> _viewMenu(BuildContext context, {required bool hasContents}) => [
    if (hasContents) PopupMenuItem(value: 'filter', onTap: () => _showFilter(context), child: const Text('Фильтр')),
    PopupMenuItem(
      value: 'settings',
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (settings) => Scaffold(
            body: SafeArea(child: SettingsScreen(mobile: true, onClose: () => Navigator.of(settings).pop())),
          ),
        ),
      ),
      child: const Text('Настройки'),
    ),
    PopupMenuItem(
      value: 'help',
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Локальные метки'),
          content: const Text(
            'Нажмите на папку или метку, чтобы открыть её. Удерживайте строку, чтобы увидеть доступные действия. '
            'Глаз меняет видимость на карте. «Показать» и «Центрировать» открывают карту.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Закрыть'))],
        ),
      ),
      child: const Text('Помощь'),
    ),
  ];

  ContextMenuAction _action(String id, String label, IconData icon, Future<void> Function(BuildContext) run) =>
      ContextMenuAction(id: id, label: label, icon: icon, iconColor: MenuColors.base, onTap: run);

  Future<void> _entryMenu(
    BuildContext context,
    LdkEditor editor,
    List<int> address,
    LandmarkTreeEntry entry, {
    bool compact = false,
  }) async {
    final file = editor.file;
    final object = entry is LandmarkTreeItem ? file.objects.elementAtOrNull(entry.index) : null;
    final item = entry is LandmarkTreeItem && object != null
        ? _nestedItem(_data!.item, editor.path, entry.index, object)
        : null;
    final folder = entry is LandmarkTreeFolder ? entry : null;
    final name = item?.name ?? folder?.name ?? 'Папка';
    final indexes = _indexes(entry, file);
    final hasObjects = indexes.isNotEmpty;
    final hasGeometry = indexes.any((index) => LandmarkGeometry.pointsOf(file.objects[index]).isNotEmpty);

    Future<void> send(bool open) async {
      if (object == null) return;
      try {
        final cache = await getTemporaryDirectory();
        final dir = Directory(p.join(cache.path, 'waypoint_view'));
        await dir.create(recursive: true);
        final bytes = const KmlSerializer().serialize([
          object,
        ], const ExportOptions(extras: {KmlSerializer.asKmz: true, KmlSerializer.embedPictures: true}));
        final path = await FileNaming.writeUnique(
          dir.path,
          '${FileNaming.exportBasename(name)}.kmz',
          (path) => File(path).writeAsBytes(bytes, flush: true),
        );
        if (open) {
          await LandmarkDocuments.open(path, chooser: true);
        } else {
          await _services.shareService.shareFile(path, mimeType: LandmarkDocuments.mimeTypeFor(path));
        }
      } on Exception catch (e) {
        if (mounted) _snack('Не удалось передать метку. $e');
      }
    }

    Future<void> copy({required bool cut}) async {
      _session.change(
        () => _session.clipboard = (
          entry: entry,
          objects: {for (final index in indexes) index: file.objects[index]},
          cut: cut ? address : null,
          source: file,
        ),
      );
      _snack(cut ? 'Готово к перемещению' : 'Скопировано');
    }

    await ContextMenuSheet.show(
      context,
      key: const Key('ldk_entry_menu'),
      keyPrefix: 'ldk_entry',
      title: name,
      env: file,
      centered: true,
      sections: [
        ContextMenuSection(
          actions: [
            if (!compact)
              _action(
                'open',
                folder == null ? 'Детали' : 'Обзор',
                Icons.open_in_new,
                (_) => _openEntry(address, entry),
              ),
            if (hasGeometry && !compact)
              _action('show', 'Показать', Icons.center_focus_strong, (_) async => _focusEntry(file, entry)),
            if (object is WaypointObject)
              _action('target', 'Задать цель', Icons.flag_outlined, (c) => ItemMenuEntries.setTarget(item!).onTap(c)),
            if (object != null) ...[
              _action('share', 'Поделиться…', Icons.share_outlined, (_) => send(false)),
              _action('open_with', 'Открыть с помощью…', Icons.open_in_new, (_) => send(true)),
            ],
            if (hasObjects && folder == null)
              _action('export', 'Экспортировать как…', Icons.file_download_outlined, (c) async {
                await LandmarkExportFlow.startMany(c, indexes.map(_objectPath).toList(), name: name);
              }),
          ],
        ),
        ContextMenuSection(
          title: 'БУФЕР ОБМЕНА',
          actions: [
            _action('copy', 'Копировать', Icons.copy_outlined, (_) => copy(cut: false)),
            if (address.isNotEmpty) _action('cut', 'Вырезать', Icons.content_cut, (_) => copy(cut: true)),
          ],
        ),
        if (!compact && entry is LandmarkTreeItem)
          ContextMenuSection(
            title: 'МУЛЬТИВЫБОР',
            actions: [
              _action('select', 'Выбрать', Icons.check_box_outlined, (_) async {
                _session.change(() => _session.selected.add(entry.index));
              }),
            ],
          ),
        ContextMenuSection(
          title: 'РЕДАКТИРОВАНИЕ',
          actions: [
            if (entry is LandmarkTreeItem && object is AreaObject)
              _action('area_tools', 'Управление метками', Icons.edit_location_alt_outlined, (c) async {
                if (!await allowDrawingReplacement(c, _services)) return;
                if (!c.mounted) return;
                _services.editMode.editObject(
                  object,
                  path: LandmarkItem.nestedPath(editor.path, entry.index),
                  save: (next) => editor.replaceObject(entry.index, next),
                );
                Navigator.of(c).popUntil((route) => route.isFirst);
              }),
            if (entry is LandmarkTreeItem && object != null)
              _action('color', 'Редактировать цвет', Icons.palette_outlined, (c) async {
                final color = await ColorPickerSheet.show(c, current: object.userMetadata.colorValue);
                if (color == null) return;
                await _guard(
                  () => editor.updateObject(
                    entry.index,
                    _services.editor.apply(object.userMetadata, MetadataPatch(set: {LandmarkMetadata.colorKey: color})),
                  ),
                );
              }),
            _action('properties', 'Редактировать параметры', Icons.edit_outlined, (c) async {
              if (entry is LandmarkTreeItem && object != null && isShape(object)) {
                final saved = await editShapeProperties(
                  c,
                  object,
                  editor: _services.editor,
                  save: (next) => editor.replaceObject(entry.index, next),
                );
                if (saved && mounted) await _reload();
                return;
              }
              final props = await LandmarkPropertiesDialog.show(
                c,
                initial: LandmarkProperties(
                  name: name,
                  description: folder?.description ?? object?.userMetadata.description ?? '',
                  comment: object?.userMetadata.comment ?? '',
                ),
              );
              if (props == null) return;
              String? text(String value) => value.trim().isEmpty ? null : value.trim();
              await _guard(() {
                if (entry is LandmarkTreeItem && object != null) {
                  return editor.updateObject(
                    entry.index,
                    _services.editor.apply(
                      object.userMetadata,
                      MetadataPatch(
                        set: {
                          LandmarkMetadata.nameKey: text(props.name),
                          LandmarkMetadata.descriptionKey: text(props.description),
                          LandmarkMetadata.commentKey: text(props.comment),
                        },
                      ),
                    ),
                  );
                }
                return editor.updateFolder(address, text(props.name), text(props.description));
              });
            }),
            if (address.isNotEmpty)
              _action('delete', 'Удалить', Icons.delete_outline, (c) async {
                final confirmed = await showConfirmDialog(
                  c,
                  title: 'Удалить «$name»?',
                  message: 'Объект будет удалён из файла меток.',
                  confirmLabel: 'Удалить',
                  cancelLabel: 'Отмена',
                );
                if (!confirmed || !mounted) return;
                await _guard(() async {
                  await editor.delete(address);
                  if (!mounted) return;
                  _session.change(() {
                    _session.afterRemoval(address);
                    _session.selected.clear();
                  });
                  if (compact && context.mounted) Navigator.pop(context);
                });
              }),
          ],
        ),
      ],
    );
  }

  Future<void> _paste(LdkEditor editor) async {
    final clipboard = _session.clipboard;
    if (clipboard == null) return;
    await _guard(() async {
      if (clipboard.cut case final source?) {
        if (clipboard.source != editor.file) throw const FormatException('Файл изменился. Выберите объект заново.');
        await editor.move(source, _address);
        if (!mounted) return;
        _session.change(() {
          _session.afterRemoval(source);
          _session.clipboard = null;
        });
      } else {
        await editor.paste(_address, clipboard.entry, clipboard.objects);
      }
    });
  }

  Widget _fileBody(LandmarkDetailsData data, LdkEditor editor, LandmarkTreeFolder folder, VoidCallback menu) {
    final registry = ref.read(descriptorRegistryProvider);
    final file = editor.file;
    final section = registry.of(LandmarkType.ldkFile).buildDetailsSections(context, data).first;
    final description = landmarkDescription(folder.description ?? (_branch ? null : file.userMetadata.description));
    return ListView(
      key: const Key('details_body'),
      padding: const EdgeInsets.only(bottom: 90),
      children: [
        LandmarkDetailsSection(
          section: _branch
              ? DetailSection(
                  title: 'ПАПКА',
                  initiallyExpanded: false,
                  fields: [
                    DetailField(label: 'Имя', valueResolver: (_) => folder.name ?? 'Папка'),
                    DetailField(
                      label: 'Путь',
                      valueResolver: (_) {
                        final names = <String>[data.folder, data.item.name];
                        var current = ldkRoot(file);
                        for (final step in _address.take(_address.length - 1)) {
                          final child = current.children[step];
                          if (child is LandmarkTreeFolder) {
                            names.add(child.name ?? 'Папка');
                            current = child;
                          }
                        }
                        return names.join(' / ');
                      },
                      isMultiline: true,
                    ),
                  ],
                )
              : DetailSection(
                  title: section.title,
                  initiallyExpanded: false,
                  fields: [
                    ...section.fields,
                    if (folder.name case final title? when title != data.item.name)
                      DetailField(label: 'Документ', valueResolver: (_) => title),
                  ],
                ),
          data: data,
          onMore: menu,
        ),
        if (description != null)
          LandmarkDetailsSection(
            section: DetailSection(
              title: 'ИНФОРМАЦИЯ',
              customBody: (_, _) =>
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: SelectableText(description)),
            ),
            data: data,
            onMore: menu,
          ),
        if (file.folderTree == null)
          const ListTile(title: Text('СОДЕРЖИМОЕ'), dense: true, key: Key('details_section_СОДЕРЖИМОЕ')),
        LdkContents(
          file: file,
          folder: folder,
          types: _session.types,
          selected: _session.selected,
          descriptors: registry,
          onSectionMenu: (type) {
            final indexes = folder.children
                .whereType<LandmarkTreeItem>()
                .where((entry) => file.objects.elementAtOrNull(entry.index)?.type == type)
                .map((entry) => entry.index)
                .toList();
            final group = LandmarkTreeFolder(children: [for (final index in indexes) LandmarkTreeItem(index)]);
            ContextMenuSheet.show(
              context,
              title: registry.of(type).sectionTitle,
              env: file,
              keyPrefix: 'ldk_section',
              centered: true,
              sections: [
                ContextMenuSection(
                  actions: [
                    _action(
                      'show',
                      'Показать все',
                      Icons.visibility_outlined,
                      (_) async => _setVisible(file, group, true),
                    ),
                    _action(
                      'hide',
                      'Убрать все',
                      Icons.visibility_off_outlined,
                      (_) async => _setVisible(file, group, false),
                    ),
                    _action('export', 'Экспортировать как…', Icons.file_download_outlined, (c) async {
                      await LandmarkExportFlow.startMany(c, indexes.map(_objectPath).toList());
                    }),
                  ],
                ),
                ContextMenuSection(
                  title: 'РЕДАКТИРОВАНИЕ',
                  actions: [
                    _action('color_all', 'Редактировать цвет', Icons.palette_outlined, (c) async {
                      final color = await ColorPickerSheet.show(c);
                      if (color != null) await _guard(() => editor.setItemsColor(indexes.toSet(), color));
                    }),
                    _action('delete_all', 'Удалить все', Icons.delete_outline, (c) async {
                      final confirmed = await showConfirmDialog(
                        c,
                        title: 'Удалить все (${indexes.length})?',
                        message: 'Выбранные объекты будут удалены из открытой папки.',
                        confirmLabel: 'Удалить',
                        cancelLabel: 'Отмена',
                      );
                      if (!confirmed || !mounted) return;
                      await _guard(() async {
                        await editor.deleteItems(_address, indexes.toSet());
                        _session.change(() => _session.selected.clear());
                      });
                    }),
                  ],
                ),
                ContextMenuSection(
                  title: 'МУЛЬТИВЫБОР',
                  actions: [
                    _action('select', 'Выбрать все', Icons.check_box_outlined, (_) async {
                      _session.change(() => _session.selected.addAll(indexes));
                    }),
                    _action('clear', 'Отменить все', Icons.check_box_outline_blank, (_) async {
                      _session.change(() => _session.selected.removeAll(indexes));
                    }),
                  ],
                ),
              ],
            );
          },
          onOpen: (position, entry) {
            if (_session.selected.isNotEmpty && entry is LandmarkTreeItem) {
              _session.change(() {
                if (!_session.selected.remove(entry.index)) _session.selected.add(entry.index);
              });
            } else {
              _openEntry([..._address, position], entry);
            }
          },
          onMenu: (position, entry) => _entryMenu(context, editor, [..._address, position], entry),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final file = _file;
    final nestedIndex = LandmarkItem.nestedIndexOf(_path);
    final nested = nestedIndex != null;
    final isLdk = data?.item.type == LandmarkType.ldkFile || nested || _branch;
    final editor = file == null ? null : LdkEditor(_services, _filePath, file);
    final root = file == null ? null : ldkRoot(file);
    final entry = nested
        ? LandmarkTreeItem(nestedIndex)
        : root == null
        ? null
        : ldkEntry(root, _address);
    final folder = entry is LandmarkTreeFolder ? entry : null;
    var name = _branch ? folder?.name ?? 'Папка' : data?.item.name ?? p.basenameWithoutExtension(_path);
    if (!nested && !_branch && file?.folderTree != null && !name.toLowerCase().endsWith('.ldk')) name = '$name.ldk';
    final descriptor = data == null ? null : ref.read(descriptorRegistryProvider).of(data.item.type);
    final shown = file != null && entry != null ? _visible(file, entry) : _services.displayRegistry.isDisplayed(_path);
    final canFocus = file == null || entry == null
        ? descriptor?.hasLocation ?? false
        : _indexes(entry, file).any((index) => LandmarkGeometry.pointsOf(file.objects[index]).isNotEmpty);
    final wholeFile = !nested && !_branch;

    return ItemHooks(
      inDetails: true,
      onOpen: (_) async {},
      onRenamed: _renamed,
      onDeleted: () {
        if (mounted) Navigator.of(context).pop(false);
      },
      child: Builder(
        builder: (context) {
          void menu() {
            if (editor != null && entry != null && (nested || _branch)) {
              _entryMenu(context, editor, _address, entry, compact: true);
            } else if (data != null) {
              ItemContextMenu.show(context, data.item, compact: true, ldkBrowser: isLdk);
            }
          }

          return Scaffold(
            key: const Key('landmark_details_screen'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            floatingActionButton: folder == null || editor == null
                ? null
                : FloatingActionButton(
                    key: const Key('details_fab'),
                    tooltip: 'Создать в открытой папке',
                    onPressed: () => _guard(() => createLdkContents(context, editor, _address)),
                    child: const Icon(Icons.add),
                  ),
            bottomNavigationBar:
                folder == null || editor == null || (_session.clipboard == null && _session.selected.isEmpty)
                ? null
                : SafeArea(
                    child: OverflowBar(
                      alignment: MainAxisAlignment.end,
                      children: [
                        if (_session.selected.isNotEmpty)
                          TextButton(
                            onPressed: () => _session.change(() => _session.selected.clear()),
                            child: Text('Снять выбор (${_session.selected.length})'),
                          ),
                        if (_session.selected.isNotEmpty)
                          TextButton(
                            onPressed: () =>
                                LandmarkExportFlow.startMany(context, _session.selected.map(_objectPath).toList()),
                            child: const Text('Экспорт выбранных'),
                          ),
                        if (_session.clipboard != null)
                          TextButton(onPressed: () => _paste(editor), child: const Text('Вставить')),
                      ],
                    ),
                  ),
            body: Column(
              children: [
                LandmarkDetailsAppBar(
                  displayName: name,
                  onMenu: () => Navigator.pop(context, true),
                  onClose: () {
                    if (isLdk) {
                      HomeNavScope.current?.closeMenu?.call();
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    } else {
                      Navigator.pop(context, false);
                    }
                  },
                  onMore: menu,
                  explorerMenu: isLdk ? (_) => _viewMenu(context, hasContents: folder != null) : null,
                ),
                if (nested && data?.object is WaypointObject)
                  SizedBox(
                    height: 120,
                    width: double.infinity,
                    child: FutureBuilder<MapLandmarkPreview?>(
                      future: _preview,
                      builder: (context, snapshot) {
                        final preview = snapshot.data;
                        final metadata = data!.object!.userMetadata;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            if (preview != null)
                              Image.memory(preview.image, fit: BoxFit.cover)
                            else
                              ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      LandmarkListIcon(
                                        userIcon: metadata.userIcon,
                                        fallback: ItemRow.iconFor(data.item.type),
                                        color: Color((metadata.colorValue ?? LandmarkItem.defaultColor) | 0xFF000000),
                                      ),
                                      if (metadata.waypointPhoto?.isNotEmpty == true)
                                        const Positioned(
                                          right: -7,
                                          top: -3,
                                          child: Icon(Icons.photo_camera, size: 12, color: Colors.black),
                                        ),
                                    ],
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Text(
                                      data.item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.black,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        shadows: [Shadow(color: Colors.white, blurRadius: 4)],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                LandmarkDetailsActionsBar(
                  displayed: shown,
                  onMore: menu,
                  onToggleDisplay: () {
                    if (file != null && entry != null) {
                      _setVisible(file, entry, !shown, wholeFile: wholeFile);
                    } else {
                      final displayed = _services.displayRegistry.toggle(_path);
                      displayed ? _services.onScreen.show(_path) : _services.onScreen.hide(_path);
                    }
                  },
                  onCenter: !canFocus
                      ? null
                      : file != null && entry != null
                      ? () => _focusEntry(file, entry, wholeFile: wholeFile)
                      : _center,
                  centerLabel: isLdk && !shown ? 'ПОКАЗАТЬ' : 'ЦЕНТРИРОВАТЬ',
                ),
                Expanded(
                  child: data == null || descriptor == null
                      ? Center(
                          child: _missing
                              ? const Text('Файл не найден')
                              : const CircularProgressIndicator(key: Key('details_loading')),
                        )
                      : folder != null && editor != null
                      ? _fileBody(data, editor, folder, menu)
                      : _branch
                      ? const Center(child: Text('Папка не найдена'))
                      : ListenableBuilder(
                          listenable: ref.read(settingsServiceProvider),
                          builder: (context, _) => LandmarkDetailsBody(
                            descriptor: descriptor,
                            data: data.withUnits(
                              ref.read(settingsServiceProvider).value.units,
                              coordinateSystem: ref.read(settingsServiceProvider).value.display.coordinateSystem,
                            ),
                            onMore: menu,
                            imported: nested,
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
