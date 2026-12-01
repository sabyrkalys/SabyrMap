import 'package:flutter/material.dart';

/// Keeps a modal [Dialog] or [AlertDialog] at its exact closed-keyboard size
/// when the on-screen keyboard opens, shifting it into the space above the
/// keyboard without shrinking its height.
class FixedSizeModal extends StatelessWidget {
  const FixedSizeModal({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: OverflowBox(
        minWidth: 0,
        maxWidth: size.width,
        minHeight: 0,
        maxHeight: size.height,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: child,
        ),
      ),
    );
  }
}
