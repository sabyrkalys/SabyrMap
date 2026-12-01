import 'dart:typed_data';

import 'icon_library_scanner.dart';
import 'icon_renderer.dart';

typedef AddImageFn = Future<void> Function(String name, Uint8List bytes);
typedef RenderIconFn = Future<Uint8List> Function(IconFile icon, String? colorHex, {IconEffects? effects});

/// Pure naming rule for a registered MapLibre image: raster icons ignore
/// color (never tinted), SVG icons are keyed by color too since a re-tint
/// needs a distinct registered image.
String symbolImageName(IconFile icon, String? colorHex) {
  if (icon.format == IconFileFormat.raster) return 'icon_raster_${icon.fileName}';
  return 'icon_svg_${icon.fileName}_${colorHex ?? ''}';
}

/// Replaces the bitmap under the same style image name when its effects
/// change. The symbol keeps its image reference while the bitmap is updated.
class IconImageCache {
  IconImageCache({required AddImageFn addImage, RenderIconFn render = renderIconBytes})
      : _addImage = addImage,
        _render = render;

  final AddImageFn _addImage;
  final RenderIconFn _render;
  final Map<String, IconEffects?> _registered = {};
  int _style = 0;

  Future<String> resolve(IconFile icon, String? colorHex, {IconEffects? effects}) async {
    final name = symbolImageName(icon, colorHex);
    if (_registered.containsKey(name) && _registered[name] == effects) return name;
    final style = _style;
    final effectiveColor = icon.format == IconFileFormat.svg ? colorHex : null;
    final bytes = await _render(icon, effectiveColor, effects: effects);
    await _addImage(name, bytes);
    if (style == _style) _registered[name] = effects;
    return name;
  }

  /// Call on every style reload -- MapLibre's registered images don't
  /// survive it, so this cache's bookkeeping must be dropped too.
  void clear() {
    _style++;
    _registered.clear();
  }
}
