
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as image;

Uint8List? _decodePhoto(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  return decoded == null ? null : Uint8List.fromList(image.encodePng(decoded));
}

class LandmarkPhoto extends StatelessWidget {
  const LandmarkPhoto({super.key, required this.bytes, this.width, this.height, this.fit = BoxFit.contain});

  final Uint8List bytes;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.memory(
    bytes,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => FutureBuilder<Uint8List?>(
      future: compute(_decodePhoto, bytes),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final decoded = snapshot.data;
        if (decoded == null) return const Icon(Icons.broken_image_outlined);
        return Image.memory(
          decoded,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
        );
      },
    ),
  );
}
