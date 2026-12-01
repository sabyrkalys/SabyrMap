import 'package:flutter/material.dart';

import '../widgets/quick_entrance.dart';

/// Диалоги обмена файлами используют одну геометрию в обеих ориентациях.
Future<T?> showLandmarkFileDialog<T>(BuildContext context, WidgetBuilder builder) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
  transitionBuilder: (_, animation, _, child) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
    child: child,
  ),
  pageBuilder: (context, _, _) => builder(context),
);

class LandmarkFileDialog extends StatelessWidget {
  const LandmarkFileDialog({super.key, required this.title, required this.content, this.actions = const []});

  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      constraints: BoxConstraints.tightFor(width: size.shortestSide * .82),
      insetPadding: EdgeInsets.symmetric(horizontal: size.shortestSide * .05, vertical: size.shortestSide * .04),
      scrollable: true,
      title: Text(title),
      content: content,
      actions: actions,
    );
  }
}
