import 'package:flutter/material.dart';

import '../app_icons.dart';
import '../l10n/app_localizations.dart';
import '../widgets/app_icon.dart';
import 'settings_model.dart';

class MenuAppearancePreview extends StatefulWidget {
  const MenuAppearancePreview({super.key, required this.initialStyle, required this.onApply});

  final MenuBarStyle initialStyle;
  final ValueChanged<MenuBarStyle> onApply;

  @override
  State<MenuAppearancePreview> createState() => _MenuAppearancePreviewState();
}

class _MenuAppearancePreviewState extends State<MenuAppearancePreview> {
  static const _icons = [AppIcons.peakMark, AppIcons.map, AppIcons.flag, AppIcons.geoTarget, AppIcons.compass];

  late MenuBarStyle _draft = widget.initialStyle;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final colors = Theme.of(context).colorScheme;
    final controls = [
      _control(
        'position',
        t.menuBarPosition,
        t.left,
        t.right,
        _draft.position,
        (value) => setState(() => _draft = _draft.copyWith(position: value)),
        divisions: 1,
      ),
      _control(
        'size',
        t.statusSize,
        t.sizeSmall,
        t.sizeLarge,
        _draft.size.toDouble(),
        (value) => setState(() => _draft = _draft.copyWith(size: value.round())),
      ),
      _control(
        'transparency',
        t.menuBarTransparency,
        t.menuBarNone,
        t.menuBarFull,
        _draft.transparency.toDouble(),
        (value) => setState(() => _draft = _draft.copyWith(transparency: value.round())),
      ),
      _control(
        'rounding',
        t.menuBarRounding,
        t.menuBarNone,
        t.menuBarFull,
        _draft.rounding.toDouble(),
        (value) => setState(() => _draft = _draft.copyWith(rounding: value.round())),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxHeight < 380 && constraints.maxWidth >= 440;
        final controlsWidth = constraints.maxWidth - 32;
        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                key: const Key('menu_appearance_content'),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      key: const Key('menu_appearance_sample'),
                      height: twoColumns ? 48 : 56,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE1E8E6),
                        borderRadius: BorderRadius.all(Radius.circular(10)),
                      ),
                      alignment: _draft.onRight ? Alignment.centerRight : Alignment.centerLeft,
                      child: DecoratedBox(
                        key: const Key('menu_appearance_sample_background'),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.withValues(alpha: _draft.opacity),
                          borderRadius: BorderRadius.circular(_draft.cornerRadius / 2),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final icon in _draft.onRight ? _icons.reversed : _icons)
                                AppIcon.menu(
                                  icon,
                                  size: 18 * _draft.scale,
                                  color: colors.onSurfaceVariant,
                                  backgroundOpacity: _draft.opacity,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 16,
                      runSpacing: twoColumns ? 2 : 4,
                      children: [
                        for (final control in controls)
                          SizedBox(width: twoColumns ? (controlsWidth - 16) / 2 : controlsWidth, child: control),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Row(
              children: [
                TextButton(
                  key: const Key('menu_appearance_reset'),
                  onPressed: () => setState(() => _draft = const MenuBarStyle()),
                  child: Text(t.resetAction),
                ),
                const Spacer(),
                TextButton(onPressed: () => widget.onApply(_draft), child: Text(t.okAction)),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _control(
    String id,
    String label,
    String start,
    String end,
    double value,
    ValueChanged<double> onChanged, {
    int divisions = MenuBarStyle.steps,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: textTheme.titleSmall),
        SizedBox(
          height: 32,
          child: SliderTheme(
            data: SliderTheme.of(
              context,
            ).copyWith(inactiveTrackColor: const Color(0xFFD7E2DF), inactiveTickMarkColor: const Color(0xFF667F78)),
            child: Slider(
              key: Key('menu_appearance_$id'),
              value: value,
              max: divisions.toDouble(),
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(start, style: textTheme.bodySmall)),
            Flexible(
              child: Text(end, textAlign: TextAlign.end, style: textTheme.bodySmall),
            ),
          ],
        ),
      ],
    );
  }
}
