import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/map_models.dart';
import '../../services/map_previews.dart';

/// Картинка карты (та же, что в «Доступных картах»), без действий по тапу;
/// пока её нет — серый плейсхолдер с иконкой карты.
class LayerDetailsPreview extends ConsumerWidget {
  const LayerDetailsPreview({super.key, required this.source, this.fromDevice = false});

  static const double height = 180;

  final MapSource? source;
  final bool fromDevice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = this.source;
    final sourceImage = fromDevice ? source?.image : null;
    final size = MediaQuery.sizeOf(context);
    final previewHeight = fromDevice ? (size.shortestSide * .234375).clamp(100.0, 180.0) : height;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final file = source == null || sourceImage != null ? null : ref.watch(mapPreviewProvider(source)).value;
    final asset = source?.thumbnailAsset;
    final ImageProvider? image = switch (sourceImage) {
      final image? => ResizeImage(
        FileImage(File(image.path)),
        width: (size.width * pixelRatio).ceil(),
        height: (previewHeight * pixelRatio).ceil(),
        policy: ResizeImagePolicy.fit,
      ),
      null when file != null => FileImage(file),
      null when asset != null => AssetImage(asset),
      _ => null,
    };
    const placeholder = ColoredBox(
      key: Key('details_preview_placeholder'),
      color: Color(0xFFE0E0E0),
      child: Center(child: Icon(Icons.map_outlined, size: 48, color: Color(0xFF9E9E9E))),
    );
    return Container(
      key: const Key('details_preview'),
      height: previewHeight,
      margin: fromDevice ? const EdgeInsets.fromLTRB(12, 8, 12, 0) : null,
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
      ),
      child: image == null
          ? placeholder
          : Image(
              image: image,
              fit: sourceImage == null ? BoxFit.cover : BoxFit.contain,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
