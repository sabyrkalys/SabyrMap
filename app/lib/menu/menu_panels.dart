import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_icons.dart';
import '../l10n/app_localizations.dart';
import '../compass/compass_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/settings_service.dart';
import '../explorer/on_screen_landmarks_panel.dart';
import '../map/screens/available_maps_screen.dart';
import '../map/screens/layers_panel.dart';
import '../map/screens/on_screen/favorite_sets_section.dart';
import '../tracks/track_recording_actions.dart';
import '../tracks/track_recording_controller.dart';
import '../app/landmark_services_provider.dart';
import '../map/drawing/drawing_actions.dart';
import '../map/tools/map_search_dialog.dart';
import 'menu_toggles.dart';
import 'menu_widgets.dart';

/// Bottom-nav destinations, in nav order; each opens its own panel.
enum MenuTab { settings, maps, waypoints, positioning, orientation }

/// [onClose] closes the open panel (e.g. after a favourite set is applied).
Widget menuPanelFor(
  MenuTab tab, {
  required double arrowCenterX,
  double? connectorWidth,
  Color? connectorBottomColor,
  VoidCallback? onClose,
  VoidCallback? onHideMenu,
  VoidCallback? onLockScreen,
  VoidCallback? onOpenTripComputer,
}) {
  return switch (tab) {
    MenuTab.settings => _SettingsPanel(
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      onClose: onClose,
      onHideMenu: onHideMenu,
      onLockScreen: onLockScreen,
    ),
    MenuTab.maps => _MapsPanel(
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      onClose: onClose,
    ),
    MenuTab.waypoints => _WaypointsPanel(
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      onClose: onClose,
    ),
    MenuTab.positioning => _PositioningPanel(
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      onClose: onClose,
      onOpenTripComputer: onOpenTripComputer,
    ),
    MenuTab.orientation => _OrientationPanel(
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      onClose: onClose,
    ),
  };
}

void _openAppSettings(BuildContext context, VoidCallback? onClose) {
  onClose?.call();
  final container = ProviderScope.containerOf(context, listen: false);
  container.read(settingsQuickEditorProvider.notifier).set(null);
  container.read(settingsOverlayProvider.notifier).open();
}

/// Checkbox bound to one persisted [MenuToggle].
class _ToggleCheckbox extends ConsumerWidget {
  const _ToggleCheckbox(this.toggle, this.label, {this.referenceStyle = false});

  final MenuToggle toggle;
  final String label;
  final bool referenceStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unified = {
      MenuToggle.waypointsTargetLine,
      MenuToggle.waypointsTargetStatus,
      MenuToggle.settingsCenterCoordinates,
      MenuToggle.settingsSk42Grid,
      MenuToggle.settingsNightMode,
    };
    if (unified.contains(toggle)) {
      final settings = ref.watch(settingsServiceProvider);
      return ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final value = settings.value;
          final checked = switch (toggle) {
            MenuToggle.waypointsTargetLine => value.line.visible,
            MenuToggle.waypointsTargetStatus => value.display.targetStatus,
            MenuToggle.settingsCenterCoordinates => value.display.centerCoordinates,
            MenuToggle.settingsSk42Grid => value.display.coordinateSystem == 'sk42',
            MenuToggle.settingsNightMode => value.display.nightMode,
            _ => false,
          };
          void setChecked(bool checked) {
            unawaited(
              settings
                  .update(
                    (current) => switch (toggle) {
                      MenuToggle.waypointsTargetLine => current.copyWith(line: current.line.copyWith(visible: checked)),
                      MenuToggle.waypointsTargetStatus => current.copyWith(
                        display: current.display.copyWith(targetStatus: checked),
                      ),
                      MenuToggle.settingsCenterCoordinates => current.copyWith(
                        display: current.display.copyWith(centerCoordinates: checked),
                      ),
                      MenuToggle.settingsSk42Grid => current.copyWith(
                        display: current.display.copyWith(coordinateSystem: checked ? 'sk42' : 'wgs84'),
                      ),
                      MenuToggle.settingsNightMode => current.copyWith(
                        display: current.display.copyWith(nightMode: checked),
                      ),
                      _ => current,
                    },
                  )
                  .catchError((Object error) {
                    debugPrint('Settings update failed: $error');
                  }),
            );
          }

          return referenceStyle
              ? ReferenceCheckboxItem(label: label, value: checked, onChanged: setChecked)
              : MenuCheckboxItem(label: label, value: checked, onChanged: setChecked);
        },
      );
    }
    return MenuCheckboxItem(
      label: label,
      value: ref.watch(menuTogglesProvider)[toggle]!,
      onChanged: (value) => ref.read(menuTogglesProvider.notifier).set(toggle, value),
    );
  }
}

class _SettingsPanel extends ConsumerWidget {
  const _SettingsPanel({
    required this.arrowCenterX,
    this.connectorWidth,
    this.connectorBottomColor,
    this.onClose,
    this.onHideMenu,
    this.onLockScreen,
  });

  final double arrowCenterX;
  final double? connectorWidth;
  final Color? connectorBottomColor;
  final VoidCallback? onClose;
  final VoidCallback? onHideMenu;
  final VoidCallback? onLockScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openSettings() {
      onClose?.call();
      ref.read(settingsQuickEditorProvider.notifier).set(null);
      ref.read(settingsOverlayProvider.notifier).open();
    }

    return MenuPanel(
      key: const Key('settings_panel'),
      title: 'НАСТРОЙКИ',
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      items: [
        MenuListItem(icon: AppIcons.fullscreen, label: 'Скрыть кнопки меню', onTap: onHideMenu),
        MenuListItem(icon: AppIcons.lock, label: 'Блокировка экрана', onTap: onLockScreen),
        const MenuListItem(icon: AppIcons.camera, label: 'Снимок экрана'),
        MenuListItem(icon: AppIcons.settings, label: 'Настройки', onTap: openSettings),
      ],
      sections: [
        MenuSection(
          title: 'ОПЦИИ',
          initiallyExpanded: true,
          referenceStyle: true,
          onSettings: openSettings,
          children: [
            const _CircularScaleOption(),
            const _ToggleCheckbox(MenuToggle.settingsNightMode, 'Ночной режим', referenceStyle: true),
            SettingsScreen(quickOptions: true, onClose: onClose),
          ],
        ),
        const MenuSection(
          title: 'ИНФОРМЕРЫ',
          initiallyExpanded: true,
          referenceStyle: true,
          children: [
            _ToggleCheckbox(MenuToggle.settingsCenterCoordinates, 'Координаты центра экрана', referenceStyle: true),
          ],
        ),
      ],
    );
  }
}

class _CircularScaleOption extends ConsumerWidget {
  const _CircularScaleOption();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsServiceProvider);
    final label = (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).circularScale;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => ReferenceCheckboxItem(
        key: const Key('circular_scale_option'),
        label: label,
        value: settings.value.display.circularScale,
        onChanged: (value) => unawaited(
          settings
              .update((current) => current.copyWith(display: current.display.copyWith(circularScale: value)))
              .catchError((Object error) => debugPrint('Settings update failed: $error')),
        ),
      ),
    );
  }
}

class _MapsPanel extends StatelessWidget {
  const _MapsPanel({required this.arrowCenterX, this.connectorWidth, this.connectorBottomColor, this.onClose});

  final double arrowCenterX;
  final double? connectorWidth;
  final Color? connectorBottomColor;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return MenuPanel(
      key: const Key('maps_panel'),
      title: 'КАРТЫ',
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      items: [
        MenuListItem(
          icon: AppIcons.folderMap,
          label: 'Доступные карты',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AvailableMapsScreen())),
        ),
        MenuListItem(
          icon: AppIcons.layers,
          label: 'Карты на экране',
          // The panel is a sheet over the map: the menu closes so changes
          // to the layers are seen at once.
          onTap: () {
            onClose?.call();
            LayersPanel.show(context);
          },
        ),
        MenuListItem(
          icon: AppIcons.download,
          label: 'Сохранить участок карты',
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const AvailableMapsScreen(saveBaseRegion: true))),
        ),
        FavoriteSetsSection(onApplied: onClose),
      ],
      sections: [
        MenuSection(
          title: 'ОПЦИИ',
          onSettings: () => _openAppSettings(context, onClose),
          children: const [
            _ToggleCheckbox(MenuToggle.mapsCacheOnly, 'Использовать только сохранённый кэш карты'),
            _ToggleCheckbox(MenuToggle.mapsLoadingIndicators, 'Индикаторы загрузки карты'),
            _ToggleCheckbox(MenuToggle.mapsMapName, 'Название карты'),
            _ToggleCheckbox(MenuToggle.mapsMapScale, 'Масштаб карты'),
            _ToggleCheckbox(MenuToggle.mapsScaleBar, 'Масштабная линейка'),
          ],
        ),
      ],
    );
  }
}

class _WaypointsPanel extends ConsumerWidget {
  const _WaypointsPanel({required this.arrowCenterX, this.connectorWidth, this.connectorBottomColor, this.onClose});

  final double arrowCenterX;
  final double? connectorWidth;
  final Color? connectorBottomColor;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MenuPanel(
      key: const Key('waypoints_panel'),
      title: 'МЕТКИ',
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      items: [
        MenuListItem(icon: AppIcons.flag, label: 'Все метки', onTap: () => ref.read(allMarkersOpenerProvider)(context)),
        MenuListItem(
          icon: AppIcons.list,
          label: 'Метки на экране',
          // Панель — шторка над картой: меню закрывается, глаз виден сразу.
          onTap: () {
            onClose?.call();
            OnScreenLandmarksPanel.show(context);
          },
        ),
        MenuListItem(
          icon: AppIcons.flagPlus,
          label: 'Новая метка',
          onTap: () => openNewMarker(context, ref, onDrawingStarted: onClose),
        ),
        MenuListItem(
          icon: AppIcons.search,
          label: (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).mapToolSearch,
          onTap: () {
            onClose?.call();
            unawaited(showMapSearch(context, ref));
          },
        ),
      ],
      sections: [
        MenuSection(
          title: 'ОПЦИИ',
          onSettings: () => _openAppSettings(context, onClose),
          children: const [
            _ToggleCheckbox(MenuToggle.waypointsNames, 'Названия меток'),
            _ToggleCheckbox(MenuToggle.waypointsTargetLine, 'Линия до цели'),
          ],
        ),
        MenuSection(
          title: 'ИНФОРМЕРЫ',
          onSettings: () => _openAppSettings(context, onClose),
          children: const [_ToggleCheckbox(MenuToggle.waypointsTargetStatus, 'Статус цели')],
        ),
      ],
    );
  }
}

class _PositioningPanel extends ConsumerWidget {
  const _PositioningPanel({
    required this.arrowCenterX,
    this.connectorWidth,
    this.connectorBottomColor,
    this.onClose,
    this.onOpenTripComputer,
  });

  final double arrowCenterX;
  final double? connectorWidth;
  final Color? connectorBottomColor;
  final VoidCallback? onClose;
  final VoidCallback? onOpenTripComputer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordingState = ref.watch(trackRecordingControllerProvider);
    final toggles = ref.watch(menuTogglesProvider);
    return MenuPanel(
      key: const Key('positioning_panel'),
      title: 'ПОЗИЦИОНИРОВАНИЕ',
      arrowCenterX: arrowCenterX,
      connectorWidth: connectorWidth,
      connectorBottomColor: connectorBottomColor,
      items: [
        MenuListItem(
          icon: AppIcons.gauge,
          label: (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).tripComputer,
          onTap: onOpenTripComputer,
        ),
        MenuSwitchItem(
          label: 'Геолокация',
          value: toggles[MenuToggle.positioningGeolocation]!,
          onChanged: (value) => ref.read(menuTogglesProvider.notifier).set(MenuToggle.positioningGeolocation, value),
        ),
        MenuSwitchItem(
          key: const Key('track_record_toggle'),
          label: 'Запись трека',
          value: recordingState is TrackRecordingActive,
          onChanged: (_) => toggleTrackRecording(context, ref, recordingState),
        ),
      ],
      sections: [
        MenuSection(
          title: 'ОПЦИИ',
          onSettings: () => _openAppSettings(context, onClose),
          children: const [
            _ToggleCheckbox(MenuToggle.positioningRotateByMovement, 'Вращать карту по движению'),
            _ToggleCheckbox(MenuToggle.positioningDistanceLine, 'Линия расстояния'),
          ],
        ),
        MenuSection(
          title: 'ИНФОРМЕРЫ',
          onSettings: () => _openAppSettings(context, onClose),
          children: const [
            _ToggleCheckbox(MenuToggle.positioningStatus, 'Статус позиционирования'),
            _ToggleCheckbox(MenuToggle.positioningRecordingStatus, 'Статус записи трека'),
          ],
        ),
      ],
    );
  }
}

/// The «Компас» switch is on while CompassScreen is open and goes off when
/// the user leaves it; it is not persisted.
class _OrientationPanel extends StatefulWidget {
  const _OrientationPanel({
    required this.arrowCenterX,
    this.connectorWidth,
    this.connectorBottomColor,
    this.onClose,
  });

  final double arrowCenterX;
  final double? connectorWidth;
  final Color? connectorBottomColor;
  final VoidCallback? onClose;

  @override
  State<_OrientationPanel> createState() => _OrientationPanelState();
}

class _OrientationPanelState extends State<_OrientationPanel> {
  bool _compassOpen = false;

  Future<void> _openCompass() async {
    setState(() => _compassOpen = true);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CompassScreen()));
    if (mounted) setState(() => _compassOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    return MenuPanel(
      key: const Key('orientation_panel'),
      title: 'ОРИЕНТИРОВАНИЕ',
      arrowCenterX: widget.arrowCenterX,
      connectorWidth: widget.connectorWidth,
      connectorBottomColor: widget.connectorBottomColor,
      items: [
        MenuSwitchItem(
          key: const Key('compass_switch'),
          icon: AppIcons.compass,
          label: 'Компас',
          value: _compassOpen,
          onChanged: (value) {
            if (value && !_compassOpen) _openCompass();
          },
        ),
      ],
      sections: [
        MenuSection(
          title: 'ОПЦИИ',
          onSettings: () => _openAppSettings(context, widget.onClose),
          children: const [
            _ToggleCheckbox(MenuToggle.orientationRotateByCompass, 'Вращать карту по компасу'),
            _ToggleCheckbox(MenuToggle.orientationShowCompass, 'Показать компас'),
          ],
        ),
        MenuSection(
          title: 'ИНФОРМЕРЫ',
          onSettings: () => _openAppSettings(context, widget.onClose),
          children: const [_ToggleCheckbox(MenuToggle.orientationCompassStatus, 'Статус компаса')],
        ),
      ],
    );
  }
}
