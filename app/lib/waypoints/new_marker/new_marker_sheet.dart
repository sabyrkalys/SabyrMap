import 'package:flutter/material.dart';

import '../../theme/app_text_scaler.dart';
import '../../widgets/quick_entrance.dart';
import 'marker_type.dart';
import 'marker_type_item.dart';
import 'section_header.dart';

/// Opens the centered picker and completes with the selected type.
Future<MarkerType?> showNewMarkerSheet(BuildContext context) {
  return showGeneralDialog<MarkerType>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black45,
    transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
      child: child,
    ),
    pageBuilder: (context, _, _) {
      final shortSide = MediaQuery.sizeOf(context).shortestSide;
      final width = shortSide * .86;
      return SafeArea(
        minimum: EdgeInsets.symmetric(horizontal: shortSide * .025, vertical: shortSide * .047),
        child: Dialog(
          constraints: BoxConstraints(maxWidth: width),
          insetPadding: EdgeInsets.zero,
          backgroundColor: NewMarkerSheet.background,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            key: const Key('new_marker_sheet'),
            width: width,
            child: NewMarkerSheet(onMarkerTypeSelected: (type) => Navigator.of(context).pop(type)),
          ),
        ),
      );
    },
  );
}

/// «Новая метка»: what can be made at the crosshair, built from
/// [markerTypes] in two sections, ЛОКАЛЬНЫЕ МЕТКИ and ИНСТРУМЕНТЫ.
class NewMarkerSheet extends StatelessWidget {
  const NewMarkerSheet({super.key, required this.onMarkerTypeSelected, this.types = markerTypes});

  static const Color background = Color(0xFFF5F6F8);
  static const Color cancelColor = Color(0xFF00A38E);

  final ValueChanged<MarkerType> onMarkerTypeSelected;
  final List<MarkerType> types;

  static const _sections = [(MarkerCategory.local, 'Локальные метки'), (MarkerCategory.tool, 'Инструменты')];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 18, 24, 8),
          child: Text(
            'Новая метка',
            style: TextStyle(
              fontSize: 20 / AppTextScaler.factor,
              height: 1.28,
              letterSpacing: 0,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (category, label) in _sections) ...[
                  SectionHeader(label: label, referenceSpacing: true),
                  for (final type in types.where((t) => t.category == category && t.parentId == null)) ...[
                    MarkerTypeItem(
                      type: type,
                      compact: true,
                      referenceSpacing: true,
                      onTap: () => onMarkerTypeSelected(type),
                    ),
                    for (final child in types.where((t) => t.parentId == type.id))
                      MarkerTypeItem(
                        type: child,
                        compact: true,
                        referenceSpacing: true,
                        onTap: () => onMarkerTypeSelected(child),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const Key('new_marker_cancel'),
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: cancelColor),
              child: const Text('ОТМЕНА', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
            ),
          ),
        ),
      ],
    );
  }
}
