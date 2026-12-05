import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/landmark_services_provider.dart';
import '../app_icons.dart';
import '../l10n/app_localizations.dart';
import 'home_nav_scope.dart';
import '../map/drawing/set_panel.dart';
import '../map/map_bearing.dart';
import '../map/map_screen.dart';
import '../maps/calibration/picture_calibration_request.dart';
import '../map/map_target.dart';
import '../settings/settings_model.dart';
import '../settings/settings_screen.dart';
import '../settings/settings_service.dart';
import '../map/screens/compare/compare_mode_screen.dart';
import '../menu/menu_panels.dart';
import '../menu/menu_widgets.dart';
import '../tracks/trip_computer.dart';
import '../system_ui.dart';
import '../widgets/app_icon.dart';
import '../widgets/quick_entrance.dart';

/// The map is always on screen. Each bottom-nav icon opens its [MenuTab]
/// panel over it; the same icon again, or a tap on the map, closes it.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  static const double _panelMargin = 5;

  MenuTab? _openTab;
  bool _menuCollapsed = false;
  bool _screenLocked = false;
  bool _showLockHint = false;
  bool _exitDialogOpen = false;
  Timer? _lockHintTimer;
  static const _screenLockChannel = MethodChannel('sabyrmap/screen_lock');

  // Немодальная шторка над картой (HomeNavScope.showSheet) — в Scaffold:
  // карта под ней принимает касания.
  final _scaffold = GlobalKey<ScaffoldState>();
  final _sheetHeight = ValueNotifier<double>(0);
  bool _adjustmentSheet = false;
  AnimationController? _sheetSlide;
  final _sheetSlides = <AnimationController, Completer<void>>{};

  /// Меню и кнопки карты по противоположным краям над немодальной шторкой.
  Widget _sheetNav(MenuBarStyle style, {double dockWidth = 0, double bottomPadding = 0}) => ListenableBuilder(
    listenable: Listenable.merge([_sheetHeight, if (_sheetSlide != null) _sheetSlide!]),
    builder: (context, child) => Positioned(
      left: 0,
      right: dockWidth,
      bottom:
          (dockWidth > 0
              ? bottomPadding
              : _sheetHeight.value * (_adjustmentSheet ? Curves.fastOutSlowIn.transform(_sheetSlide?.value ?? 1) : 1)) +
          (_adjustmentSheet ? 0 : 8),
      child: child!,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (MapSideButtons.builder case final buttons? when style.onRight)
          Padding(
            padding: EdgeInsets.only(left: 16, bottom: _adjustmentSheet ? 8 : 0),
            child: Builder(builder: buttons),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: _BottomNav(
              style: style,
              destinations: _adjustmentSheet ? [_destinations.first, _destinations.last] : _destinations,
              selectedIndex: null,
              collapsed: _menuCollapsed || _edgeToEdgeSheet,
              onExpand: () {
                if (_edgeToEdgeSheet) {
                  _closeSheet();
                  _onNavSelected(0);
                } else {
                  setState(() => _menuCollapsed = false);
                }
              },
              onCollapse: _collapseMenu,
              onSelected: (index) {
                final destination = _adjustmentSheet && index == 1 ? _destinations.length - 1 : index;
                _closeSheet();
                _onNavSelected(destination);
              },
            ),
          ),
        ),
        if (MapSideButtons.builder case final buttons? when !style.onRight)
          Padding(
            padding: EdgeInsets.only(right: 16, bottom: _adjustmentSheet ? 8 : 0),
            child: Builder(builder: buttons),
          ),
      ],
    ),
  );
  PersistentBottomSheetController? _sheet;
  WidgetBuilder? _dockedSheetBuilder;
  LocalHistoryEntry? _dockedSheetEntry;
  bool _informationSheet = false;
  bool _edgeToEdgeSheet = false;

  bool get _hasSheet => _sheet != null || _dockedSheetEntry != null;

  void _closeSheet() {
    _dockedSheetEntry?.remove();
    _sheet?.close();
  }

  Future<void> _openDockedSheet(WidgetBuilder builder, {bool information = false, bool edgeToEdge = false}) {
    _closeSheet();
    final route = ModalRoute.of(context);
    if (route == null) return _openSheet(builder);
    final container = ProviderScope.containerOf(context, listen: false);
    final closed = Completer<void>();
    late final LocalHistoryEntry entry;
    entry = LocalHistoryEntry(
      onRemove: () {
        closed.complete();
        if (!mounted || !identical(_dockedSheetEntry, entry)) return;
        setState(() {
          _dockedSheetEntry = null;
          _dockedSheetBuilder = null;
          _informationSheet = false;
          _edgeToEdgeSheet = false;
        });
        _sheetHeight.value = 0;
        container.read(mapSheetOpenProvider.notifier).set(_hasSheet);
      },
    );
    route.addLocalHistoryEntry(entry);
    setState(() {
      _dockedSheetEntry = entry;
      _dockedSheetBuilder = builder;
      _informationSheet = information;
      _edgeToEdgeSheet = edgeToEdge;
      _adjustmentSheet = false;
      _sheetSlide = null;
      _openTab = null;
    });
    container.read(mapSheetOpenProvider.notifier).set(true);
    return closed.future;
  }

  Future<void> _openSheet(WidgetBuilder builder, {bool adjustment = false}) {
    _closeSheet();
    final container = ProviderScope.containerOf(context, listen: false);
    // В шторке — только панель: меню и кнопки карты над ней стоят в Stack
    // главного экрана (_sheetNav), и пустые места между ними пропускают
    // касания к карте (Material шторки забирал бы их все).
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration;
    final slide = adjustment ? AnimationController(vsync: this, duration: duration, reverseDuration: duration) : null;
    if (slide != null) {
      final dismissed = Completer<void>();
      _sheetSlides[slide] = dismissed;
      slide.addStatusListener((status) {
        if (status == AnimationStatus.dismissed && !dismissed.isCompleted) dismissed.complete();
      });
    }
    final controller = _scaffold.currentState!.showBottomSheet(
      (sheetContext) => MeasureSize(
        onSize: (size) => _sheetHeight.value = size.height,
        // Во всю ширину, как модальные шторки.
        child: SizedBox(width: double.infinity, child: builder(sheetContext)),
      ),
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints.tightFor(width: MediaQuery.sizeOf(context).width),
      transitionAnimationController: slide,
      elevation: 0,
      enableDrag: false,
    );
    setState(() {
      _sheet = controller;
      _adjustmentSheet = adjustment;
      _sheetSlide = slide;
      _openTab = null;
    });
    container.read(mapSheetOpenProvider.notifier).set(true);
    return controller.closed.whenComplete(() async {
      // Scaffold completes closed when reverse starts, before the sheet leaves
      // the screen. Keep the controller and navigation alive until it finishes.
      final dismissed = _sheetSlides[slide];
      if (slide != null && dismissed != null) {
        if (!slide.isDismissed) await dismissed.future;
        if (_sheetSlides.remove(slide) != null) slide.dispose();
      }
      if (!mounted || !identical(_sheet, controller)) return;
      _sheet = null;
      _adjustmentSheet = false;
      _sheetSlide = null;
      _sheetHeight.value = 0;
      if (mounted) {
        setState(() {});
        container.read(mapSheetOpenProvider.notifier).set(_hasSheet);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _screenLockChannel.setMethodCallHandler((call) async {
      if (call.method == 'toggle' && _isMapOnTop()) _setScreenLocked(!_screenLocked);
      if (call.method != 'zoom' || !_isMapOnTop() || _screenLocked || _openTab != null || _hasSheet) {
        return false;
      }
      final container = ProviderScope.containerOf(context, listen: false);
      if (container.read(settingsOverlayProvider) ||
          !container.read(settingsServiceProvider).value.display.zoomControls.volume) {
        return false;
      }
      try {
        return await const MethodChannel('sabyrmap/map').invokeMethod<bool>('stepMapZoom', call.arguments) ?? false;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      }
    });
  }

  void _collapseMenu() {
    setState(() {
      _openTab = null;
      _menuCollapsed = true;
    });
  }

  void _setScreenLocked(bool locked) {
    if (locked) {
      _closeSheet();
      final container = ProviderScope.containerOf(context, listen: false);
      container.read(crosshairMenuOpenProvider.notifier).close();
      container.read(settingsOverlayProvider.notifier).close();
    }
    ProviderScope.containerOf(context, listen: false).read(screenLockProvider.notifier).set(locked);
    _lockHintTimer?.cancel();
    setState(() {
      _screenLocked = locked;
      _showLockHint = locked;
      _openTab = null;
    });
    if (locked) {
      _lockHintTimer = Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _showLockHint = false);
      });
    }
  }

  @override
  void dispose() {
    _lockHintTimer?.cancel();
    _screenLockChannel.setMethodCallHandler(null);
    HomeNavScope.current = null;
    final dockedSheet = _dockedSheetEntry;
    _dockedSheetEntry = null;
    dockedSheet?.remove();
    _sheetHeight.dispose();
    for (final entry in _sheetSlides.entries) {
      entry.key.dispose();
      if (!entry.value.isCompleted) entry.value.complete();
    }
    _sheetSlides.clear();
    super.dispose();
  }

  bool _isMapOnTop() => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  void _closeSheetOnMapTouch(PointerDownEvent event) {
    if (!_hasSheet || _informationSheet) return;
    MapTouchGuard.consume(event.pointer);
    _closeSheet();
  }

  static const _destinations = [
    _NavDestination(key: Key('nav_settings'), icon: AppIcons.peakMark, label: 'Настройки'),
    _NavDestination(key: Key('nav_map'), icon: AppIcons.map, label: 'Карты'),
    _NavDestination(key: Key('nav_waypoints'), icon: AppIcons.flag, label: 'Метки'),
    _NavDestination(key: Key('nav_positioning'), icon: AppIcons.geoTarget, label: 'Позиционирование'),
    _NavDestination(key: Key('nav_compass'), icon: AppIcons.compass, label: 'Ориентирование'),
  ];

  void _onNavSelected(int index) {
    final tab = MenuTab.values[index];
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(crosshairMenuOpenProvider.notifier).close();
    // Карта повёрнута — компас с замком: нажатие возвращает её на север,
    // меню ориентирования не открывается.
    if (tab == MenuTab.orientation && container.read(mapBearingProvider)) {
      container.read(mapBearingProvider.notifier).northUp();
      setState(() => _openTab = null);
      return;
    }
    setState(() => _openTab = _openTab == tab ? null : tab);
  }

  Future<void> _confirmExit() async {
    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final exit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        constraints: BoxConstraints.tightFor(width: MediaQuery.sizeOf(dialogContext).width * 0.75),
        content: Text(t.exitQuestion),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t.exitNo)),
          TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(t.exitYes)),
        ],
      ),
    );
    _exitDialogOpen = false;
    if (exit == true && mounted) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final openTab = _openTab;
    return Consumer(
      builder: (context, ref, _) {
        final settings = ref.watch(settingsServiceProvider);
        final settingsOpen = ref.watch(settingsOverlayProvider);
        final crosshairOpen = ref.watch(crosshairMenuOpenProvider);
        final tripOpen = ref.watch(tripComputerOpenProvider);
        final editMode = ref.watch(landmarkServicesProvider).editMode;
        final calibrating = ref.watch(pictureCalibrationProvider) != null;
        return ListenableBuilder(
          listenable: Listenable.merge([settings, editMode]),
          builder: (context, _) => MapSystemUi(
            showStatusBar: !settings.value.display.hideStatusBar || openTab == MenuTab.settings || settingsOpen,
            showOnLockScreen: settings.value.display.showOnLockScreen,
            keepScreenOn: settings.value.display.keepScreenOn && !settingsOpen,
            child: _buildShell(
              context,
              openTab,
              settings.value.display.confirmExit,
              settingsOpen || crosshairOpen || calibrating || (editMode.state.target?.isNew ?? false),
              settings.value.display.menuBarStyle,
              tripOpen,
            ),
          ),
        );
      },
    );
  }

  Widget _buildShell(
    BuildContext context,
    MenuTab? openTab,
    bool confirmExit,
    bool mapBackAction,
    MenuBarStyle style,
    bool tripOpen,
  ) {
    void setTripComputer(bool open) {
      ProviderScope.containerOf(context, listen: false).read(tripComputerOpenProvider.notifier).set(open);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemNavigationBarStyle(Theme.of(context).brightness),
      // System back closes an open panel before it can leave the app.
      child: PopScope(
        canPop: openTab == null && !tripOpen && !_screenLocked && !confirmExit,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || _screenLocked) return;
          if (openTab != null) {
            setState(() => _openTab = null);
          } else if (tripOpen && !mapBackAction && !_hasSheet) {
            setTripComputer(false);
          } else if (confirmExit && !mapBackAction && !_hasSheet) {
            _confirmExit();
          }
        },
        child: Stack(
          children: [
            Scaffold(
              key: _scaffold,
              resizeToAvoidBottomInset: false,
              // The nav panel is half transparent and doesn't span the full width,
              // so the map must continue underneath it.
              extendBody: true,
              // Builder: the extendBody bottom padding only exists below the Scaffold.
              // Шторки над картой ставят это меню над собой (HomeNavScope).
              body: HomeNavScope.current = HomeNavScope(
                buildNav: (onSelected) => _BottomNav(
                  style: style,
                  destinations: _destinations,
                  selectedIndex: null,
                  collapsed: _menuCollapsed,
                  onExpand: () => setState(() => _menuCollapsed = false),
                  onCollapse: _collapseMenu,
                  onSelected: onSelected,
                ),
                select: _onNavSelected,
                openSheet: _openSheet,
                openMapAdjustmentSheet: (builder) => _openSheet(builder, adjustment: true),
                openDockedSheet: _openDockedSheet,
                openEdgeToEdgeSheet: (builder) => _openDockedSheet(builder, edgeToEdge: true),
                openInformationSheet: (builder) => _openDockedSheet(builder, information: true),
                isMapOnTop: _isMapOnTop,
                closeMenu: () {
                  if (_openTab != null) setState(() => _openTab = null);
                },
                child: Builder(
                  builder: (context) {
                    final padding = MediaQuery.paddingOf(context);
                    final viewport = MediaQuery.sizeOf(context);
                    final landscape = viewport.width > viewport.height;
                    final dockWidth = _dockedSheetBuilder != null && landscape
                        ? viewport.width / 2 - (_informationSheet || _edgeToEdgeSheet ? 0 : 8)
                        : 0.0;
                    final sideWidth = tripOpen && landscape ? viewport.width * .40 : 0.0;
                    final bottomHeight = tripOpen && !landscape ? viewport.height * .30 : 0.0;
                    return Stack(
                      children: [
                        // Касание двигает карту; остальные немодальные шторки
                        // закрываются, а «Информация» обновляется при движении.
                        // «Информация» лежит поверх карты: её открытие и закрытие
                        // не меняют размер MapView и положение прицела.
                        Positioned.fill(
                          key: const Key('home_map_viewport'),
                          right: sideWidth,
                          bottom: bottomHeight,
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: _closeSheetOnMapTouch,
                            child: const MapScreen(),
                          ),
                        ),
                        if (tripOpen)
                          Positioned(
                            left: landscape ? null : 0,
                            right: 0,
                            top: landscape ? 0 : null,
                            bottom: 0,
                            width: landscape ? sideWidth : null,
                            height: landscape ? null : bottomHeight,
                            child: TripComputerPanel(onClose: () => setTripComputer(false)),
                          ),
                        if (_dockedSheetBuilder case final builder?)
                          Positioned(
                            left: landscape ? null : 0,
                            right: 0,
                            top: landscape ? 0 : null,
                            bottom: 0,
                            width: landscape ? dockWidth : null,
                            child: SafeArea(
                              top: landscape,
                              bottom: false,
                              child: MeasureSize(
                                onSize: (size) => _sheetHeight.value = size.height,
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: Builder(builder: builder),
                                ),
                              ),
                            ),
                          ),
                        if (_hasSheet && !_informationSheet)
                          _sheetNav(style, dockWidth: dockWidth, bottomPadding: padding.bottom),
                        if (_hasSheet && _informationSheet && MapSideButtons.builder != null)
                          ValueListenableBuilder<double>(
                            valueListenable: _sheetHeight,
                            builder: (context, height, _) => Positioned(
                              right: dockWidth + 16,
                              bottom: (dockWidth > 0 ? padding.bottom : height) + 8,
                              child: Builder(builder: MapSideButtons.builder!),
                            ),
                          ),
                        // Режим сравнения слоёв: панель над нижним меню.
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: padding.bottom,
                          child: Consumer(
                            builder: (context, ref, _) => switch (ref.watch(compareRequestProvider)) {
                              final ids? => CompareModeScreen(key: ValueKey(ids), layerIds: ids),
                              null => const SizedBox.shrink(),
                            },
                          ),
                        ),
                        if (openTab != null) ...[
                          Positioned.fill(
                            // Любое касание карты — тап или начало сдвига —
                            // закрывает меню и доходит до карты: она сразу
                            // двигается.
                            child: Listener(
                              key: const Key('menu_panel_barrier'),
                              behavior: HitTestBehavior.translucent,
                              onPointerDown: (event) {
                                MapTouchGuard.consume(event.pointer);
                                setState(() => _openTab = null);
                              },
                            ),
                          ),
                          Positioned(
                            // The nav icons sit inside a SafeArea, so a side system
                            // bar (landscape) shifts them; the panel follows.
                            left: padding.left + _panelMargin,
                            right: padding.right + _panelMargin,
                            top: padding.top + _panelMargin,
                            // With extendBody the bottom padding is the nav panel's
                            // height; the panel's arrow fills the gap down to it.
                            bottom: padding.bottom,
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final width = constraints.maxWidth;
                                final itemWidth = _BottomNav.itemWidth(
                                  style,
                                  width + 2 * _panelMargin,
                                  _destinations.length,
                                );
                                final visualIndex = style.onRight
                                    ? _destinations.length - 1 - openTab.index
                                    : openTab.index;
                                final navStart = style.onRight ? width - itemWidth * _destinations.length : 0.0;
                                final panelWidth = width.clamp(0.0, MenuPanel.maxWidth);
                                final left = navStart.clamp(0.0, width - panelWidth);
                                final arrow = navStart - left + itemWidth * (visualIndex + .5);
                                return Stack(
                                  children: [
                                    Positioned(
                                      left: left,
                                      width: panelWidth,
                                      top: 0,
                                      bottom: 0,
                                      child: Align(
                                        alignment: Alignment.bottomLeft,
                                        child: QuickEntrance(
                                          key: ValueKey(openTab),
                                          offset: const Offset(0, 6),
                                          child: menuPanelFor(
                                            openTab,
                                            arrowCenterX: arrow,
                                            connectorWidth: _BottomNav._indicatorSize * (itemWidth / 50),
                                            connectorBottomColor: Theme.of(context).colorScheme.secondaryContainer,
                                            onClose: () => setState(() => _openTab = null),
                                            onLockScreen: () => _setScreenLocked(true),
                                            onHideMenu: _collapseMenu,
                                            onOpenTripComputer: () {
                                              setState(() => _openTab = null);
                                              setTripComputer(true);
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              // Пока рисуется набор точек, его шторка стоит у нижнего края, а
              // меню — над ней.
              bottomNavigationBar: Consumer(
                builder: (context, ref, _) {
                  if (_screenLocked ||
                      tripOpen ||
                      ref.watch(pictureCalibrationProvider) != null ||
                      ref.watch(settingsOverlayProvider) ||
                      !ref.watch(mapHudVisibleProvider) ||
                      ref.watch(mapTemporaryHudHiddenProvider)) {
                    return const SizedBox.shrink();
                  }
                  final landmarkServices = ref.watch(landmarkServicesProvider);
                  final editMode = landmarkServices.editMode;
                  return ListenableBuilder(
                    listenable: Listenable.merge([editMode, landmarkServices.measureController]),
                    builder: (context, _) {
                      final nav = _BottomNav(
                        style: style,
                        destinations: _destinations,
                        selectedIndex: openTab?.index,
                        collapsed: _menuCollapsed,
                        onExpand: () => setState(() => _menuCollapsed = false),
                        onCollapse: _collapseMenu,
                        onSelected: _onNavSelected,
                      );
                      // Шторка над картой: меню — её часть, над ней.
                      if (_hasSheet) return const SizedBox.shrink();
                      if (!SetPanel.isActive(editMode) && !landmarkServices.measureController.state.panelVisible) {
                        return nav;
                      }
                      // Меню — над шторкой: она сама отступает от системных
                      // кнопок, меню — нет.
                      return Padding(
                        padding: EdgeInsets.only(bottom: ref.watch(setPanelHeightProvider) + 8),
                        child: MediaQuery.removePadding(context: context, removeBottom: true, child: nav),
                      );
                    },
                  );
                },
              ),
            ),
            if (_screenLocked) ...[
              const Positioned.fill(
                child: ColoredBox(key: Key('screen_lock_barrier'), color: Colors.transparent),
              ),
              Positioned(
                left: 5 + MediaQuery.paddingOf(context).left,
                bottom: 4 + MediaQuery.paddingOf(context).bottom,
                child: const IgnorePointer(
                  child: SizedBox(
                    key: Key('screen_locked_icon'),
                    width: 48,
                    height: 48,
                    child: Center(child: AppIcon(AppIcons.lock, size: 32, color: Colors.white)),
                  ),
                ),
              ),
              if (_showLockHint)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 70 + MediaQuery.paddingOf(context).bottom,
                  child: IgnorePointer(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xE6303030),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            child: Text(
                              'Удерживайте кнопку уменьшения громкости для разблокировки экрана',
                              key: Key('screen_lock_hint'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white, fontSize: 14, decoration: TextDecoration.none),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavDestination {
  const _NavDestination({required this.key, required this.icon, required this.label});

  final Key key;
  final String icon;
  final String label;
}

/// Compact bottom nav: a configurable panel sitting 5 dp from the
/// selected screen edge, sized to its 40 dp icons (10 dp gap between them and
/// 5 dp to the panel edge). Material's [NavigationBar] always spreads
/// destinations across the full width, hence the custom widget.
class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.style,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.collapsed = false,
    this.onExpand,
    this.onCollapse,
  });

  static const double _height = 60;
  static const double _iconSize = 40;
  static const double _indicatorSize = 48;
  static const double _indicatorRadius = 12;
  static const double _screenMargin = 5;

  /// Зазор под меню у нижнего края экрана (системные кнопки спрятаны).
  static const double _bottomGap = 4;

  static double itemWidth(MenuBarStyle style, double width, int count) =>
      (50 * style.scale).clamp(0.0, ((width - 2 * _screenMargin) / count).clamp(0.0, width));

  final MenuBarStyle style;
  final List<_NavDestination> destinations;
  final int? selectedIndex;
  final ValueChanged<int> onSelected;
  final bool collapsed;
  final VoidCallback? onExpand;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = itemWidth(style, constraints.maxWidth, destinations.length);
          final scale = width / 50;
          final height = _height * scale;
          final radius = style.cornerRadius.clamp(0.0, height / 2);
          return Padding(
            padding: const EdgeInsets.fromLTRB(_screenMargin, 0, _screenMargin, _bottomGap),
            child: Align(
              alignment: style.onRight ? Alignment.bottomRight : Alignment.bottomLeft,
              heightFactor: 1,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: collapsed ? 1 : 0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOutCubic,
                builder: (context, progress, _) => Container(
                  key: const Key('bottom_nav'),
                  height: height,
                  width: width * (destinations.length - (destinations.length - 1) * progress),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer.withValues(alpha: style.opacity * (1 - progress)),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: ClipRect(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Stack(
                        children: [
                          for (var i = destinations.length - 1; i >= 0; i--)
                            if (i == 0 || progress < 1)
                              Positioned(
                                left: style.onRight ? null : i * width * (1 - progress),
                                right: style.onRight ? i * width * (1 - progress) : null,
                                top: 0,
                                child: IgnorePointer(
                                  ignoring: i > 0 && collapsed,
                                  child: Opacity(
                                    opacity: i == 0 ? 1 : 1 - progress,
                                    child: _buildItem(
                                      destinations[i],
                                      selected: i == selectedIndex,
                                      onTap: collapsed ? onExpand! : () => onSelected(i),
                                      onLongPress: i == 0 && !collapsed ? onCollapse : null,
                                      colorScheme: colorScheme,
                                      backgroundOpacity: style.opacity * (1 - progress),
                                      scale: scale,
                                    ),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildItem(
    _NavDestination destination, {
    required bool selected,
    required VoidCallback onTap,
    required VoidCallback? onLongPress,
    required ColorScheme colorScheme,
    required double backgroundOpacity,
    required double scale,
  }) {
    return Semantics(
      key: destination.key,
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: Tooltip(
        message: destination.label,
        triggerMode: onLongPress == null ? TooltipTriggerMode.longPress : TooltipTriggerMode.manual,
        child: InkResponse(
          onTap: onTap,
          onLongPress: onLongPress,
          radius: _indicatorSize * scale / 2,
          child: SizedBox(
            width: 50 * scale,
            height: _height * scale,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (selected)
                  Positioned(
                    top: 0,
                    bottom: 6 * scale,
                    child: Container(
                      key: const Key('nav_indicator'),
                      width: _indicatorSize * scale,
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(_indicatorRadius)),
                      ),
                    ),
                  ),
                AppIcon.menu(
                  destination.icon,
                  size: _iconSize * scale,
                  color: selected ? colorScheme.onSecondaryContainer : colorScheme.onSurfaceVariant,
                  backgroundOpacity: selected ? 1 : backgroundOpacity,
                ),
                // Компас с замком: карта повёрнута от севера.
                // Белый, в тёмной обводке (тот же замок крупнее под ним):
                // виден и на тёмном круге компаса, и на светлом меню.
                if (destination.key == const Key('nav_compass'))
                  Positioned(
                    left: 6,
                    top: 9,
                    child: Consumer(
                      builder: (context, ref, _) => ref.watch(mapBearingProvider)
                          ? SizedBox(
                              key: const Key('nav_compass_lock'),
                              width: 18,
                              height: 18,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  AppIcon(AppIcons.lockBadge, size: 18, color: colorScheme.onSurfaceVariant),
                                  const AppIcon(AppIcons.lockBadge, size: 12, color: Colors.white),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
