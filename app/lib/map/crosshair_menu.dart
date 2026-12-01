import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_icons.dart';
import '../menu/menu_widgets.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_icon.dart';

/// Context card opened by tapping the map crosshair, with shortcuts beside
/// the main actions. An existing target has its own two actions.
class CrosshairMenu extends StatefulWidget {
  const CrosshairMenu({
    super.key,
    required this.hasTarget,
    required this.onSetTarget,
    required this.onRemoveTarget,
    required this.onNewWaypoint,
    required this.onTargetWaypoint,
    required this.onInfo,
    this.landmarkShortcut,
    this.triangleAlignment = 0,
    this.triangleOnTop = false,
  });

  static const _newMarkerLabel = 'Новая метка...';
  static const _toolsLabel = 'Инструменты...';
  static const _actionPadding = .22;
  static const _actionIcon = .48;
  static const _shortcutWidth = .91;

  static double rowHeightOf(BuildContext context) =>
      math.max(kMinInteractiveDimension * .96, MediaQuery.textScalerOf(context).scale(16) * 1.6);

  static double triangleWidthOf(BuildContext context) => rowHeightOf(context) * .43;

  static double preferredWidth(BuildContext context, Size viewport) {
    final style = AppTextStyles.menuItem(context);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    var labelWidth = 0.0;
    for (final label in [_newMarkerLabel, _toolsLabel]) {
      painter.text = TextSpan(text: label, style: style);
      painter.layout();
      labelWidth = math.max(labelWidth, painter.width);
    }
    painter.dispose();
    final rowHeight = rowHeightOf(context);
    final actionWidth = labelWidth + rowHeight * (3 * _actionPadding + _actionIcon + 2 * _shortcutWidth) + 2;
    return math.max(viewport.shortestSide * .444, actionWidth);
  }

  static const tools = [
    'Поиск на карте (по имени)',
    'Спроектировать местоположение',
    'Автомаршрутизация',
    'Измерение',
    'Уклон',
    'Оповещение о сближении',
    'Поделиться',
  ];

  final bool hasTarget;
  final VoidCallback onSetTarget;
  final VoidCallback onRemoveTarget;
  final VoidCallback onNewWaypoint;
  final VoidCallback onTargetWaypoint;
  final VoidCallback onInfo;
  final Widget? landmarkShortcut;
  final double triangleAlignment;
  final bool triangleOnTop;

  @override
  State<CrosshairMenu> createState() => _CrosshairMenuState();
}

class _CrosshairMenuState extends State<CrosshairMenu> {
  bool _showTools = false;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: CrosshairMenu.preferredWidth(context, MediaQuery.sizeOf(context))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.triangleOnTop) _triangle(context),
          Flexible(
            child: ClipRRect(
              key: const Key('crosshair_menu'),
              borderRadius: BorderRadius.circular(12),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Material(
                  color: MenuPanel.background,
                  child: SingleChildScrollView(
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.hasTarget)
                            _buildTarget()
                          else if (_showTools)
                            _buildTools(context)
                          else
                            _buildMain(context),
                          if (widget.hasTarget || !_showTools)
                            if (widget.landmarkShortcut case final shortcut?) ...[const Divider(height: 1), shortcut],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (!widget.triangleOnTop) _triangle(context),
        ],
      ),
    );
  }

  Widget _triangle(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Align(
      alignment: Alignment(widget.triangleAlignment, 0),
      child: CustomPaint(
        key: const Key('crosshair_menu_triangle'),
        size: Size(CrosshairMenu.triangleWidthOf(context), CrosshairMenu.rowHeightOf(context) * .35),
        painter: _TrianglePainter(MenuPanel.background, pointUp: widget.triangleOnTop),
      ),
    ),
  );

  Widget _buildMain(BuildContext context) {
    final rowHeight = CrosshairMenu.rowHeightOf(context);
    final sidePadding = rowHeight * CrosshairMenu._actionPadding;
    final style = AppTextStyles.menuItem(context);
    final disabled = AppTextStyles.menuItemDisabled(context).color;
    Widget action(String icon, String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sidePadding),
        child: Row(
          children: [
            AppIcon(icon, size: rowHeight * CrosshairMenu._actionIcon, color: style.color),
            SizedBox(width: sidePadding),
            Expanded(
              child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
    Widget shortcut(String key, String icon, [VoidCallback? onTap]) => SizedBox(
      width: rowHeight * CrosshairMenu._shortcutWidth,
      child: IconButton(
        key: Key(key),
        padding: EdgeInsets.zero,
        onPressed: onTap,
        icon: AppIcon(icon, size: rowHeight * .39, color: onTap == null ? disabled : style.color),
      ),
    );
    Widget row(Widget action, [List<Widget> shortcuts = const []]) => SizedBox(
      height: rowHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: action),
          for (final shortcut in shortcuts) ...[
            VerticalDivider(width: 1, indent: 8, endIndent: 8, color: Theme.of(context).colorScheme.outlineVariant),
            shortcut,
          ],
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(action(AppIcons.arrowRight, 'Задать цель', widget.onSetTarget)),
        row(action(AppIcons.flagPlus, CrosshairMenu._newMarkerLabel, widget.onNewWaypoint), [
          shortcut('crosshair_menu_pin', AppIcons.pinPlus),
          shortcut('crosshair_menu_camera', AppIcons.camera),
        ]),
        row(action(AppIcons.wrench, CrosshairMenu._toolsLabel, () => setState(() => _showTools = true)), [
          shortcut('crosshair_menu_info', AppIcons.info, widget.onInfo),
          shortcut('crosshair_menu_share', AppIcons.export),
        ]),
      ],
    );
  }

  Widget _buildTarget() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MenuListItem(icon: AppIcons.close, label: 'Убрать цель', onTap: widget.onRemoveTarget),
        MenuListItem(icon: AppIcons.pinPlus, label: 'Путевая точка', onTap: widget.onTargetWaypoint),
      ],
    );
  }

  Widget _buildTools(BuildContext context) {
    final style = AppTextStyles.sectionHeader(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const Key('crosshair_menu_tools_back'),
          onTap: () => setState(() => _showTools = false),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Transform.flip(flipX: true, child: AppIcon(AppIcons.arrowRight, size: 24, color: style.color)),
                  const SizedBox(width: 16),
                  Text('Инструменты', style: style),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, thickness: 0.5, color: Color(0xFFDADCE0)),
        for (final tool in CrosshairMenu.tools) MenuListItem(label: tool),
      ],
    );
  }
}

class _TrianglePainter extends CustomPainter {
  const _TrianglePainter(this.color, {required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, pointUp ? size.height : 0)
      ..lineTo(size.width, pointUp ? size.height : 0)
      ..lineTo(size.width / 2, pointUp ? 0 : size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrianglePainter oldDelegate) => oldDelegate.color != color || oldDelegate.pointUp != pointUp;
}
