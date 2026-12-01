import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'settings_model.dart';

class GridStylePreview extends StatefulWidget {
  const GridStylePreview({super.key, required this.density, required this.labels, required this.onApply});

  final GridDensity density;
  final bool labels;
  final void Function(GridDensity, bool) onApply;

  @override
  State<GridStylePreview> createState() => _GridStylePreviewState();
}

class _GridStylePreviewState extends State<GridStylePreview> {
  late bool _labels = widget.labels;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final labels = [t.gridDensityLow, t.gridDensityMedium, t.gridDensityHigh];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ColoredBox(
                  color: colors.surfaceContainerHigh,
                  child: CustomPaint(
                    key: const Key('grid_style_sample'),
                    painter: _GridSample(
                      divisions: 4 << widget.density.index,
                      labels: _labels,
                      color: colors.primary,
                      labelStyle: theme.textTheme.labelSmall!,
                    ),
                    child: const SizedBox(height: 54),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(t.gridDensity, style: theme.textTheme.titleSmall),
              for (var i = 0; i < labels.length; i++)
                ListTile(
                  key: ValueKey('grid_density_$i'),
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: EdgeInsets.zero,
                  selected: i == widget.density.index,
                  leading: Icon(i == widget.density.index ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                  title: Text(labels[i]),
                  onTap: () => widget.onApply(GridDensity.values[i], _labels),
                ),
              const Divider(height: 1),
              CheckboxListTile(
                key: const Key('grid_auxiliary_labels'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _labels,
                title: Text(t.gridAuxiliaryLabels),
                onChanged: (value) => setState(() => _labels = value ?? false),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.outlineVariant),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => widget.onApply(widget.density, _labels), child: Text(t.okAction)),
        ),
      ],
    );
  }
}

class _GridSample extends CustomPainter {
  const _GridSample({required this.divisions, required this.labels, required this.color, required this.labelStyle});

  final int divisions;
  final bool labels;
  final Color color;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 1;
    for (var i = 1; i < divisions; i++) {
      final x = i * size.width / divisions;
      paint.color = color.withValues(alpha: i.isEven ? .48 : .24);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var i = 1; i < 4; i++) {
      final y = i * size.height / 4;
      paint.color = color.withValues(alpha: i.isEven ? .48 : .24);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    if (labels) {
      final text = TextPainter(
        text: TextSpan(
          text: '45°  30′',
          style: labelStyle.copyWith(color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(size.width / 2 + 4, 3));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_GridSample oldDelegate) =>
      oldDelegate.divisions != divisions ||
      oldDelegate.labels != labels ||
      oldDelegate.color != color ||
      oldDelegate.labelStyle != labelStyle;
}
