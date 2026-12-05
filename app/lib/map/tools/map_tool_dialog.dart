import 'package:flutter/material.dart';

import '../../theme/app_text_scaler.dart';
import '../../theme/app_theme.dart' show appFontFamily, appFontFamilyFallback;
import '../../widgets/quick_entrance.dart';

Future<T?> showMapToolDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black54,
  transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
  transitionBuilder: (_, animation, _, child) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
    child: child,
  ),
  pageBuilder: (context, _, _) => SafeArea(child: builder(context)),
);

class MapToolDialog extends StatelessWidget {
  const MapToolDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.onLayout,
    this.isResultList = false,
    this.titlePadding = const EdgeInsets.fromLTRB(24, 21.6, 24, 16),
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 14),
    this.actionsPadding,
    this.maxHeightFactor,
    this.widthFactor = .85625,
  });

  static const ink = Color(0xFF212121);
  static const accent = Color(0xFF009688);
  static const bodyText = TextStyle(
    fontFamily: appFontFamily,
    fontFamilyFallback: appFontFamilyFallback,
    fontSize: 14 / AppTextScaler.factor,
    color: ink,
    letterSpacing: 1.2,
    height: 1.4,
  );

  final Widget title;
  final Widget content;
  final List<Widget> actions;
  final VoidCallback? onLayout;
  final bool isResultList;
  final EdgeInsetsGeometry titlePadding, contentPadding;
  final EdgeInsetsGeometry? actionsPadding;
  final double? maxHeightFactor;
  final double widthFactor;

  static Widget action(String label, VoidCallback? onPressed, {Key? key}) => TextButton(
    key: key,
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: accent,
      minimumSize: const Size(64, 54),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: bodyText.copyWith(fontWeight: FontWeight.w400, letterSpacing: .84),
    ),
    child: Text(label),
  );

  static void revealFocusedInput(FocusNode focus) {
    if (!focus.hasFocus) return;
    var target = focus.context;
    target?.visitAncestorElements((element) {
      if (element.widget is TextField) {
        target = element;
        return false;
      }
      return true;
    });
    if (target case final visible?) {
      Scrollable.ensureVisible(visible, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final shortSide = screen.shortestSide;
    final heightFactor = maxHeightFactor ?? (isResultList ? .9 : null);
    return Dialog(
      constraints: BoxConstraints(
        maxWidth: shortSide * widthFactor,
        maxHeight: heightFactor == null ? double.infinity : screen.height * heightFactor,
      ),
      insetPadding: EdgeInsets.symmetric(horizontal: shortSide * .025, vertical: screen.height < 500 ? 4 : 16),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: titlePadding,
            child: DefaultTextStyle(
              style: bodyText.copyWith(fontSize: 20 / AppTextScaler.factor, height: 1.28, letterSpacing: 1.17),
              child: title,
            ),
          ),
          Flexible(
            child: isResultList
                ? content
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (onLayout case final callback?) {
                        WidgetsBinding.instance.addPostFrameCallback((_) => callback());
                      }
                      return SingleChildScrollView(padding: contentPadding, child: content);
                    },
                  ),
          ),
          Padding(
            padding: actionsPadding ?? EdgeInsets.fromLTRB(12, isResultList ? 12 : 18, 12, 4),
            child: isResultList && actions.length > 1
                ? OverflowBar(alignment: MainAxisAlignment.spaceBetween, children: actions)
                : Wrap(alignment: WrapAlignment.end, children: actions),
          ),
        ],
      ),
    );
  }
}
