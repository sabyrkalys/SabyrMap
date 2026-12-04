import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_icons.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_icon.dart';

const double _itemHeight = 40;
const double _headerHeight = 36;
const double _iconSize = 20;
const double _horizontalPadding = 14;
const double _iconTextGap = 12;
const Color _dividerColor = Color(0xFFDADCE0);

/// Floating menu panel shown over the map: a title with a help button,
/// the main items, then collapsible sections, and a down-arrow pointing at
/// the nav icon that opened it. Scrolls when taller than the space it gets.
class MenuPanel extends StatefulWidget {
  const MenuPanel({
    super.key,
    required this.title,
    required this.items,
    this.sections = const [],
    required this.arrowCenterX,
    this.connectorWidth,
    this.connectorBottomColor,
  });

  static const double arrowWidth = 48;
  static const double arrowHeight = 8;
  static const double maxWidth = 400;
  static final Color background = Colors.white.withValues(alpha: 0.95);

  final String title;
  final List<Widget> items;
  final List<MenuSection> sections;

  /// Horizontal center of the connector, from the panel's left edge.
  final double arrowCenterX;

  /// Width of the rectangular connector matching the active nav button.
  final double? connectorWidth;

  /// Bottom colour of the connector gradient (matches the bottom nav bar).
  final Color? connectorBottomColor;

  @override
  State<MenuPanel> createState() => _MenuPanelState();
}

class _MenuPanelState extends State<MenuPanel> {
  late bool _sectionsExpanded = widget.sections.any((s) => s.initiallyExpanded);

  @override
  Widget build(BuildContext context) {
    final hasSections = widget.sections.isNotEmpty;
    final style = AppTextStyles.sectionHeader(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: MenuPanel.maxWidth),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final connectorW = widget.connectorWidth ?? MenuPanel.arrowWidth;
          final maxLeft = (constraints.maxWidth - connectorW).clamp(0.0, double.infinity);
          final connectorLeft = (widget.arrowCenterX - connectorW / 2).clamp(0.0, maxLeft);
          final rightGap = constraints.maxWidth - (connectorLeft + connectorW);
          final cardRadius = BorderRadius.only(
            topLeft: const Radius.circular(6),
            topRight: const Radius.circular(6),
            bottomLeft: Radius.circular(connectorLeft < 6 ? 0 : 6),
            bottomRight: Radius.circular(rightGap < 6 ? 0 : 6),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: cardRadius,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    key: const Key('menu_panel_card'),
                    borderRadius: cardRadius,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Material(
                        color: MenuPanel.background,
                        child: SingleChildScrollView(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            alignment: Alignment.bottomCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _PanelHeader(title: widget.title),
                                ...widget.items,
                                if (hasSections && !_sectionsExpanded)
                                  InkWell(
                                    key: const Key('menu_section_ОПЦИИ'),
                                    onTap: () => setState(() => _sectionsExpanded = true),
                                    child: SizedBox(
                                      height: _headerHeight,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: _horizontalPadding),
                                        child: Row(
                                          children: [
                                            Icon(Icons.unfold_more, size: 18, color: style.color),
                                            const SizedBox(width: 8),
                                            Text('ОПЦИИ', style: style),
                                          ],
                                        ),
                                      ),
                                    ),
                                  )
                                else if (hasSections)
                                  for (final section in widget.sections) ...[
                                    const Divider(height: 1, thickness: 0.5, color: _dividerColor),
                                    MenuSection(
                                      key: section.key,
                                      title: section.title,
                                      initiallyExpanded: true,
                                      referenceStyle: section.referenceStyle,
                                      onSettings: section.onSettings,
                                      children: section.children,
                                    ),
                                  ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: connectorLeft),
                child: CustomPaint(
                  key: const Key('menu_panel_arrow'),
                  size: Size(connectorW, MenuPanel.arrowHeight),
                  painter: _DownArrowPainter(
                    MenuPanel.background,
                    widget.connectorBottomColor ?? MenuPanel.background,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.sectionHeader(context);
    return SizedBox(
      height: _headerHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: _horizontalPadding, right: 4),
        child: Row(
          children: [
            Text(title, style: style),
            const SizedBox(width: 8),
            const Expanded(child: Divider(color: _dividerColor, thickness: 0.5)),
            // Help content is not designed yet.
            IconButton(
              key: const Key('menu_panel_help'),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: null,
              icon: AppIcon(AppIcons.helpCircle, size: _iconSize, color: style.color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Optional icon + label row. Without [onTap] it is a placeholder in the disabled style.
class MenuListItem extends StatelessWidget {
  const MenuListItem({super.key, this.icon, required this.label, this.onTap});

  final String? icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final style = onTap == null ? AppTextStyles.menuItemDisabled(context) : AppTextStyles.menuItem(context);
    final icon = this.icon;
    return InkWell(
      onTap: onTap,
      child: _MenuRow(
        leading: icon == null ? null : AppIcon(icon, size: _iconSize, color: style.color),
        label: Text(label, style: style),
      ),
    );
  }
}

class MenuSwitchItem extends StatelessWidget {
  const MenuSwitchItem({super.key, this.icon, required this.label, required this.value, required this.onChanged});

  final String? icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.menuItem(context);
    final icon = this.icon;
    return InkWell(
      onTap: () => onChanged(!value),
      child: _MenuRow(
        leading: icon == null ? null : AppIcon(icon, size: _iconSize, color: style.color),
        label: Text(label, style: style),
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

class MenuCheckboxItem extends StatelessWidget {
  const MenuCheckboxItem({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: _MenuRow(
        label: Text(label, style: AppTextStyles.menuItem(context)),
        trailing: Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
      ),
    );
  }
}

/// Compact checkbox row used by the settings menu.
class ReferenceCheckboxItem extends StatelessWidget {
  const ReferenceCheckboxItem({
    super.key,
    required this.label,
    required this.value,
    this.onChanged,
    this.showGear = false,
    this.onSettings,
    this.subtitle,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool showGear;
  final VoidCallback? onSettings;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final style = change == null ? AppTextStyles.menuItemDisabled(context) : AppTextStyles.menuItem(context);
    return InkWell(
      onTap: change == null ? null : () => change(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Padding(
          padding: const EdgeInsets.only(left: 8, right: 12),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Checkbox(
                  value: value,
                  onChanged: change == null ? null : (v) => change(v ?? false),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: style),
                      if (subtitle != null)
                        Text(subtitle!, style: style.copyWith(fontSize: 12, color: const Color(0xFF757575))),
                    ],
                  ),
                ),
              ),
              if (onSettings != null)
                IconButton(
                  key: const Key('quick_option_settings'),
                  icon: const Icon(Icons.settings, size: 21, color: Color(0xFFB0B0B0)),
                  onPressed: onSettings,
                )
              else if (showGear)
                const Icon(Icons.settings, size: 21, color: Color(0xFFB0B0B0)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Collapsible section: an upper-case title with a gear icon; tapping the
/// header shows or hides [children]. Starts collapsed.
class MenuSection extends StatefulWidget {
  const MenuSection({
    super.key,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
    this.referenceStyle = false,
    this.onSettings,
  });

  final String title;
  final List<Widget> children;
  final bool initiallyExpanded;
  final bool referenceStyle;
  final VoidCallback? onSettings;

  @override
  State<MenuSection> createState() => _MenuSectionState();
}

class _MenuSectionState extends State<MenuSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.sectionHeader(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: Key('menu_section_${widget.title}'),
          onTap: () => setState(() => _expanded = !_expanded),
          child: SizedBox(
            height: _headerHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _horizontalPadding),
              child: Row(
                children: [
                  if (widget.referenceStyle) ...[
                    Text(widget.title, style: style),
                    const SizedBox(width: 8),
                    const Expanded(child: Divider(color: Color(0xFFDADCE0), thickness: 0.5)),
                    if (widget.title == 'ОПЦИИ') ...[
                      const SizedBox(width: 8),
                      if (widget.onSettings != null)
                        IconButton(
                          key: Key('menu_section_settings_${widget.title}'),
                          tooltip: 'Настройки',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                          onPressed: widget.onSettings,
                          icon: AppIcon(AppIcons.gear, size: _iconSize, color: style.color),
                        )
                      else
                        AppIcon(AppIcons.gear, size: _iconSize, color: style.color),
                    ],
                  ] else ...[
                    Expanded(child: Text(widget.title, style: style)),
                    if (widget.onSettings != null)
                      IconButton(
                        key: Key('menu_section_settings_${widget.title}'),
                        tooltip: 'Настройки',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        onPressed: widget.onSettings,
                        icon: AppIcon(AppIcons.gear, size: _iconSize, color: style.color),
                      )
                    else
                      AppIcon(AppIcons.gear, size: _iconSize, color: style.color),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (_expanded) ...widget.children,
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({this.leading, required this.label, this.trailing});

  final Widget? leading;
  final Widget label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final leading = this.leading;
    final trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _itemHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _horizontalPadding, vertical: 6),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: _iconTextGap)],
            Expanded(child: label),
            if (trailing != null) ...[const SizedBox(width: _iconTextGap), trailing],
          ],
        ),
      ),
    );
  }
}

class _DownArrowPainter extends CustomPainter {
  const _DownArrowPainter(this.topColor, this.bottomColor);

  final Color topColor;
  final Color bottomColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, -1, size.width, size.height + 2);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_DownArrowPainter oldDelegate) =>
      oldDelegate.topColor != topColor || oldDelegate.bottomColor != bottomColor;
}
