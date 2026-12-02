import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_text_scaler.dart';
import '../../widgets/quick_entrance.dart';
import 'map_tool.dart';
import 'map_tool_icon.dart';

Future<MapTool?> showMapToolsSheet(BuildContext context) => showGeneralDialog<MapTool>(
  context: context,
  useRootNavigator: false,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black54,
  transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
  transitionBuilder: (context, animation, _, child) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
    child: child,
  ),
  pageBuilder: (context, _, _) {
    final shortSide = MediaQuery.sizeOf(context).shortestSide;
    final width = shortSide * .85625;
    return SafeArea(
      minimum: EdgeInsets.symmetric(horizontal: shortSide * .025, vertical: shortSide * .047),
      child: Dialog(
        constraints: BoxConstraints(maxWidth: width),
        insetPadding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          key: const Key('map_tools_sheet'),
          width: width,
          child: MapToolsSheet(onSelected: (tool) => Navigator.of(context).pop(tool)),
        ),
      ),
    );
  },
);

/// The first tools step is a picker; individual workflows are connected separately.
class MapToolsSheet extends StatelessWidget {
  const MapToolsSheet({super.key, required this.onSelected});

  // Reference sizes are final sp; the app already enlarges text by AppTextScaler.factor.
  static const foreground = Color(0xFF212121);
  static const secondary = Color(0xFF757575);
  static const cancelColor = Color(0xFF009E91);

  final ValueChanged<MapTool> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
          child: Text(
            t.mapToolsTitle,
            style: const TextStyle(
              fontSize: 20 / AppTextScaler.factor,
              height: 1.28,
              letterSpacing: 0,
              color: foreground,
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            key: const Key('map_tools_list'),
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final tool in MapTool.values.where((tool) => !tool.coordinateAction))
                  _ToolRow(tool: tool, t: t, onTap: () => onSelected(tool)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          t.mapToolsCoordinatesSection,
                          style: const TextStyle(
                            fontSize: 14 / AppTextScaler.factor,
                            height: 1.46,
                            letterSpacing: 0,
                            color: secondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Expanded(child: Divider(height: 1, thickness: 1, color: Color(0xFFDEDEDE))),
                    ],
                  ),
                ),
                for (final tool in MapTool.values.where((tool) => tool.coordinateAction))
                  _ToolRow(tool: tool, t: t, onTap: () => onSelected(tool)),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const Key('map_tools_cancel'),
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                foregroundColor: cancelColor,
                minimumSize: const Size(64, 54),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 14 / AppTextScaler.factor,
                  letterSpacing: 0,
                  fontWeight: FontWeight.w400,
                ),
              ),
              child: Text(t.cancel.toUpperCase()),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool, required this.t, required this.onTap});

  final MapTool tool;
  final AppLocalizations t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = tool.subtitle(t);
    return InkWell(
      key: Key('map_tool_${tool.name}'),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: tool.nested ? 48 : (subtitle == null ? 52 : 55.2)),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            tool.nested ? 68 : 24,
            subtitle == null ? 6 : 8,
            6,
            subtitle == null ? 6 : 8,
          ),
          child: Row(
            children: [
              MapToolIcon(tool: tool, color: MapToolsSheet.foreground),
              SizedBox(width: tool.nested ? 8 : 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.title(t),
                      style: TextStyle(
                        fontSize: 18 / AppTextScaler.factor,
                        letterSpacing: 0,
                        height: 1.22,
                        fontWeight: FontWeight.w400,
                        fontStyle: tool.nested ? FontStyle.italic : FontStyle.normal,
                        color: MapToolsSheet.foreground,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 14 / AppTextScaler.factor,
                          letterSpacing: 0,
                          height: 1.22,
                          fontStyle: FontStyle.italic,
                          color: MapToolsSheet.secondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
