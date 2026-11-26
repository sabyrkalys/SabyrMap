import 'dart:async';
import 'dart:math';

import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:app/landmarks/on_screen/on_screen_registry.dart';
import 'package:app/landmarks/on_screen/on_screen_saver.dart';
import 'package:app/landmarks/on_screen/on_screen_sort.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:app/landmarks/settings/settings_keys.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../app/landmark_services_provider.dart';
import '../dialogs/confirm_dialog.dart';
import '../home/home_nav_scope.dart';
import '../map/map_crosshair.dart';
import '../map/map_focus.dart';
import '../settings/settings_service.dart';
import '../map/screens/layers_panel.dart' show onScreenPanelBackground;
import 'context_menu_sheet.dart';
import 'descriptors/context_menu_action.dart';
import 'descriptors/context_menu_section.dart';
import 'descriptors/menu_env.dart';
import 'details/landmark_details_format.dart';
import 'details/landmark_details_screen.dart';
import 'details/landmark_geometry.dart';
import 'item_menu/item_context_menu.dart';
import 'item_menu/item_hooks.dart';
import 'item_menu/item_menu_entries.dart' show MenuColors;
import 'item_row.dart';
import 'ldk/ldk_create_dialog.dart';

/// «Метки на экране»: все метки, что сейчас на экране — новые и
/// загруженные попадают сюда сами. Глаз прячет метку на карте, оставляя её
/// в списке; «Убрать все» снимает метки с экрана (файлы не трогаются).
class OnScreenLandmarksPanel extends ConsumerStatefulWidget {
  const OnScreenLandmarksPanel({super.key});

  // Немодальная шторка над картой: меню над ней, карта под ней живая.
  static Future<void> show(BuildContext context) =>
      HomeNavScope.showSheet(context, (_) => const OnScreenLandmarksPanel(), dockInLandscape: true);

  /// Файлы меток (с подпапками, без объектов внутри `.ldk`), что на экране.
  static List<LandmarkItem> itemsOf(LandmarkServices services, OnScreenRegistry onScreen) => [
    for (final item in services.index.inFolder(services.paths.landmarks, recursive: true))
      if (onScreen.isOnScreen(item.path)) item,
  ];

  @override
  ConsumerState<OnScreenLandmarksPanel> createState() => _OnScreenLandmarksPanelState();
}

class _OnScreenLandmarksPanelState extends ConsumerState<OnScreenLandmarksPanel> {
  static const Color _ink = Color(0xFF333333);
  static const Color _faded = Color(0xFF9E9E9E);

  late final LandmarkServices _services = ref.read(landmarkServicesProvider);
  late final OnScreenRegistry _onScreen = ref.read(onScreenRegistryProvider);
  late OnScreenSort _sort =
      OnScreenSort.decode(_services.settings.getString(SettingsKeys.onScreenSort)) ?? const OnScreenSort();
  List<LandmarkItem> _items = const [];
  String? _groupPath;
  Map<String, int> _groupCounts = const {};
  final _centers = <LandmarkItem, LatLng?>{};
  int _positionRevision = 0;

  /// Контекст под [ItemHooks]: меню метки находит хуки в нём.
  BuildContext? _hooksContext;

  @override
  void initState() {
    super.initState();
    _onScreen.addListener(_reload);
    _services.index.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _onScreen.removeListener(_reload);
    _services.index.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    final index = _services.index;
    final group = _groupPath;
    final path = group != null && _onScreen.isOnScreen(group) && index.byPath(group) != null ? group : null;
    final items = path == null
        ? OnScreenLandmarksPanel.itemsOf(_services, _onScreen)
        : index.nestedIn(path).where((item) => _onScreen.isOnScreen(item.path)).toList();
    final counts = <String, int>{};
    for (final item in index.items) {
      if (item.isNested && _onScreen.isOnScreen(item.path)) {
        counts.update(item.filePath, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    final changed = !listEquals(_items, items);
    setState(() {
      _groupPath = path;
      _groupCounts = counts;
      _items = items;
    });
    if (changed) unawaited(_loadCenters(items));
  }

  Future<LatLng?> _centerOf(LandmarkItem item) async {
    if (item.latitude case final latitude?) {
      if (item.longitude case final longitude?) return LatLng(latitude, longitude);
    }
    final object = await _services.geometry.objectFor(item);
    final center = LandmarkGeometry.centerOf(object);
    return center == null ? null : LatLng(center.latitude, center.longitude);
  }

  Future<void> _loadCenters(List<LandmarkItem> items) async {
    final revision = ++_positionRevision;
    final positions = <LandmarkItem, LatLng?>{};
    for (final item in items) {
      positions[item] = _centers.containsKey(item) ? _centers[item] : await _centerOf(item);
      if (!mounted || revision != _positionRevision) return;
    }
    setState(
      () => _centers
        ..clear()
        ..addAll(positions),
    );
  }

  void _openGroup(String? path) {
    _groupPath = path;
    _reload();
  }

  Future<void> _centerMap(LandmarkItem item) async {
    final point = _centers.containsKey(item) ? _centers[item] : await _centerOf(item);
    if (mounted && point != null) ref.read(mapFocusProvider.notifier).focus(point);
  }

  Future<void> _openDetails(String path) async {
    await LandmarkDetailsScreen.open(context, path);
  }

  Future<void> _openMenu(LandmarkItem item) async {
    final host = _hooksContext ?? context;
    final object = await _services.geometry.objectFor(item);
    if (!host.mounted) return;
    final sections = item.isNested ? const <ContextMenuSection>[] : ItemContextMenu.sectionsFor(host, item);
    await ContextMenuSheet.show(
      host,
      key: const Key('on_screen_item_menu'),
      centered: true,
      title: item.name,
      keyPrefix: 'item_menu',
      env: MenuEnv(services: _services, item: item, object: object),
      sections: [
        ContextMenuSection(
          actions: [
            if (LandmarkGeometry.centerOf(object) != null)
              ContextMenuAction(
                id: 'center',
                label: 'Показать',
                icon: Icons.my_location,
                iconColor: MenuColors.base,
                onTap: (_) => _centerMap(item),
              ),
            ContextMenuAction(
              id: 'remove_from_screen',
              label: 'Убрать',
              icon: Icons.playlist_remove,
              iconColor: MenuColors.base,
              onTap: (_) async => _onScreen.removeAll([item.path]),
            ),
          ],
        ),
        for (final section in sections)
          ContextMenuSection(
            title: section.title,
            isRadio: section.isRadio,
            keepsOpen: section.keepsOpen,
            actions: [
              for (final action in section.actions)
                if (action.id != 'display') action,
            ],
          ),
      ],
    );
  }

  Future<void> _removeAll() async {
    final items = _items;
    if (items.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Убрать все',
      message: 'Вы уверены?',
      confirmLabel: 'ДА',
      cancelLabel: 'НЕТ',
    );
    if (!ok) return;
    _onScreen.removeAll(items.map((i) => i.path));
  }

  /// «Сохранить все»: метки на экране — в один файл меток (.ldk).
  Future<void> _saveAll() async {
    final paths = [for (final i in _items) i.path];
    if (paths.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final props = await LdkCreateDialog.show(context);
    if (props == null) return;
    try {
      final path = await OnScreenSaver.saveAll(
        _services,
        paths,
        name: props.name,
        comment: props.comment,
        description: props.description,
      );
      messenger.showSnackBar(
        SnackBar(content: Text('Сохранено в ${ref.read(markerGroupFoldersProvider).display(path)}')),
      );
    } on Exception catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не удалось сохранить: $e')));
    }
  }

  void _openAllMarkers() {
    final navigator = Navigator.of(context);
    final open = ref.read(allMarkersOpenerProvider);
    navigator.pop();
    open(navigator.context);
  }

  void _setSort(OnScreenSort sort) {
    setState(() => _sort = sort);
    _services.settings.setString(SettingsKeys.onScreenSort, sort.encode());
  }

  Future<void> _openSectionMenu() {
    final paths = [for (final i in _items) i.path];
    final anyVisible = paths.any(_onScreen.isVisible);
    final anyHidden = paths.any((path) => !_onScreen.isVisible(path));
    ContextMenuAction sortAction(String id, String label, OnScreenSort sort) => ContextMenuAction(
      id: id,
      label: label,
      icon: Icons.sort,
      iconColor: MenuColors.select,
      isSelected: (_) => _sort == sort,
      onTap: (_) async => _setSort(sort),
    );
    List<ContextMenuAction> pair(String id, String label, OnScreenSortField field, {bool alpha = false}) => [
      sortAction('sort_${id}_asc', '$label ${alpha ? '(a-z)' : '(1-9)'}', OnScreenSort(field: field)),
      sortAction(
        'sort_${id}_desc',
        '$label ${alpha ? '(z-a)' : '(9-1)'}',
        OnScreenSort(field: field, ascending: false),
      ),
    ];
    return ContextMenuSheet.show(
      context,
      key: const Key('on_screen_section_menu'),
      centered: true,
      title: 'Метки',
      keyPrefix: 'on_screen_menu',
      env: this,
      sections: [
        ContextMenuSection(
          actions: [
            ContextMenuAction(
              id: 'save_all',
              label: 'Сохранить все',
              icon: Icons.save,
              iconColor: MenuColors.base,
              isEnabled: (_) => paths.isNotEmpty,
              onTap: (_) => _saveAll(),
            ),
            ContextMenuAction(
              id: 'remove_all',
              label: 'Убрать все',
              icon: Icons.playlist_remove,
              iconColor: MenuColors.base,
              isEnabled: (_) => paths.isNotEmpty,
              onTap: (_) => _removeAll(),
            ),
          ],
        ),
        // Только то, что изменит состояние: все видны — «Скрыть все», все
        // скрыты — «Показать все», часть скрыта — оба.
        if (anyHidden || anyVisible)
          ContextMenuSection(
            title: 'Показать',
            actions: [
              if (anyHidden)
                ContextMenuAction(
                  id: 'show_all',
                  label: 'Показать все',
                  icon: Icons.visibility,
                  iconColor: MenuColors.select,
                  onTap: (_) async => _onScreen.showAll(paths),
                ),
              if (anyVisible)
                ContextMenuAction(
                  id: 'hide_all',
                  label: 'Скрыть все',
                  icon: Icons.visibility_off_outlined,
                  iconColor: MenuColors.select,
                  onTap: (_) async => _onScreen.hideAll(paths),
                ),
            ],
          ),
        ContextMenuSection(
          title: 'Сортировать по',
          isRadio: true,
          actions: [
            ...pair('type', 'Тип', OnScreenSortField.type, alpha: true),
            ...pair('name', 'Имя', OnScreenSortField.name, alpha: true),
            ...pair('date', 'Дата', OnScreenSortField.date),
            ...pair('distance', 'Расстояние от центра экрана', OnScreenSortField.distance),
            ...pair('altitude', 'Высота', OnScreenSortField.altitude),
            ...pair('icon', 'Иконка', OnScreenSortField.icon),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final crosshair = ref.watch(mapCrosshairProvider);
    final center = crosshair == null ? null : (latitude: crosshair.latitude, longitude: crosshair.longitude);
    final items = _sort.apply([
      for (final item in _items)
        if (_centers[item] case final point?)
          item.copyWith(latitude: point.latitude, longitude: point.longitude)
        else
          item,
    ], center: center);
    final size = MediaQuery.sizeOf(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: size.width > size.height ? size.height : size.height * .45),
      child: Container(
        decoration: const BoxDecoration(
          color: onScreenPanelBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 12)],
        ),
        child: SafeArea(
          top: false,
          child: ItemHooks(
            onOpen: _openDetails,
            child: Builder(
              builder: (hooksContext) {
                _hooksContext = hooksContext;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(),
                      _sectionHeader(items.length),
                      Flexible(
                        child: items.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                  'На экране нет меток',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _faded),
                                ),
                              )
                            : ListView.builder(
                                key: ValueKey(_groupPath),
                                shrinkWrap: true,
                                itemCount: items.length,
                                itemBuilder: (_, index) => _row(items[index], center),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Row(
    children: [
      const Icon(Icons.view_list, size: 24, color: _ink),
      const SizedBox(width: 12),
      const Expanded(
        child: Text(
          'Метки на экране',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Color(0xFF212121)),
        ),
      ),
      IconButton(
        key: const Key('on_screen_all_markers'),
        tooltip: 'Все метки',
        icon: const Icon(Icons.folder_special_outlined, size: 22, color: _ink),
        onPressed: _openAllMarkers,
      ),
      IconButton(
        key: const Key('on_screen_remove_all'),
        tooltip: 'Убрать все',
        icon: const Icon(Icons.playlist_remove, size: 22, color: _ink),
        onPressed: _removeAll,
      ),
      IconButton(
        key: const Key('on_screen_close'),
        tooltip: _groupPath == null ? 'Закрыть' : 'Выход',
        icon: Icon(_groupPath == null ? Icons.close : Icons.arrow_back, size: 22, color: _ink),
        onPressed: () => _groupPath == null ? Navigator.of(context).pop() : _openGroup(null),
      ),
    ],
  );

  Widget _sectionHeader(int count) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _groupPath == null ? 'МЕТКИ' : 'ФАЙЛ МЕТОК',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF616161)),
              ),
              Text(
                _groupPath == null ? '$count элем.' : _services.index.byPath(_groupPath!)?.name ?? '',
                style: const TextStyle(fontSize: 13, color: _faded),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        IconButton(
          key: const Key('on_screen_section_menu_button'),
          icon: const Icon(Icons.more_vert, color: _ink),
          onPressed: _openSectionMenu,
        ),
      ],
    ),
  );

  Widget _row(LandmarkItem item, ({double latitude, double longitude})? center) {
    final visible = _onScreen.isVisible(item.path);
    final distance = OnScreenSort.distanceFrom(center, item);
    final bearing = OnScreenSort.bearingFrom(center, item);
    final isGroup = item.type == LandmarkType.ldkFile;
    final color = visible ? Color(item.displayColor | 0xFF000000) : _faded;
    return InkWell(
      key: ValueKey(item.path),
      onTap: () => isGroup ? _openGroup(item.path) : _centerMap(item),
      onLongPress: () => _openMenu(item),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            IconButton(
              icon: Icon(ItemRow.iconFor(item.type), color: color, size: 30),
              tooltip: 'Действия',
              onPressed: () => _openMenu(item),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, color: visible ? const Color(0xFF212121) : _faded),
                  ),
                  if (isGroup || distance != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (isGroup)
                          Expanded(
                            child: Text(
                              '${_groupCounts[item.path] ?? 0} элем.',
                              style: const TextStyle(fontSize: 13, color: _faded),
                            ),
                          ),
                        if (distance != null) ...[
                          Flexible(
                            flex: 2,
                            child: ListenableBuilder(
                              listenable: ref.read(settingsServiceProvider),
                              builder: (context, _) => Text(
                                DetailsFormat.distance(distance, units: ref.read(settingsServiceProvider).value.units),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, color: Color(0xFF757575)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Transform.rotate(
                            angle: (bearing ?? 0) * pi / 180,
                            child: const Icon(Icons.arrow_upward, size: 16, color: Color(0xFF757575)),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
            IconButton(
              key: Key('on_screen_eye_${item.name}'),
              tooltip: visible ? 'Скрыть' : 'Показать',
              icon: Icon(visible ? Icons.visibility : Icons.visibility_off_outlined, color: visible ? _ink : _faded),
              onPressed: () => _onScreen.toggle(item.path),
            ),
          ],
        ),
      ),
    );
  }
}
