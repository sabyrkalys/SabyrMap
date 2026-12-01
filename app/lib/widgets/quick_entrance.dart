import 'package:flutter/material.dart';

/// A short entrance that doesn't delay hit testing or change layout.
class QuickEntrance extends StatelessWidget {
  const QuickEntrance({super.key, required this.child, this.offset = Offset.zero});

  static const duration = Duration(milliseconds: 140);
  static const curve = Curves.easeOutCubic;

  final Widget child;
  final Offset offset;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reducedMotion ? Duration.zero : duration,
      curve: curve,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: offset * (1 - value), child: child),
      ),
    );
  }
}
