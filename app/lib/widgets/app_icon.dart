import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders one of the bundled [AppIcons] SVGs, tinted with the ambient
/// [IconTheme] so it follows light/dark theme, unless [color] is given.
class AppIcon extends StatelessWidget {
  const AppIcon(this.asset, {super.key, this.size, this.color, this.outlineColor});

  factory AppIcon.menu(String asset, {required double size, required Color color, required double backgroundOpacity}) {
    final transparent = backgroundOpacity == 0;
    return AppIcon(
      asset,
      size: size,
      color: transparent ? Colors.white : color,
      outlineColor: transparent ? Colors.black.withValues(alpha: .9) : null,
    );
  }

  final String asset;
  final double? size;
  final Color? color;
  final Color? outlineColor;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final resolvedSize = size ?? theme.size ?? 24;
    final resolvedColor = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    SvgPicture picture(Color tint) => SvgPicture.asset(
      asset,
      width: resolvedSize,
      height: resolvedSize,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );

    final outline = outlineColor;
    if (outline == null) return picture(resolvedColor);
    final width = (resolvedSize / 32).clamp(1.0, 1.8);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final offset in [Offset(-width, 0), Offset(width, 0), Offset(0, -width), Offset(0, width)])
          Transform.translate(offset: offset, child: picture(outline)),
        picture(resolvedColor),
      ],
    );
  }
}
