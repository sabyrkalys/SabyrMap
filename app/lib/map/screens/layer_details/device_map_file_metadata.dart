import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../maps/overlays/kml_overlay_parser.dart';
import '../../orthophoto/orthophoto_extent.dart';
import '../../transfer/map_file_transfer.dart';

class DeviceMapFileMetadata {
  const DeviceMapFileMetadata({this.modified, this.author, this.imageHref, this.binding, this.extent});

  final DateTime? modified;
  final String? author;
  final String? imageHref;
  final String? binding;
  final MbtilesExtent? extent;
}

final deviceMapFileMetadataProvider = FutureProvider.autoDispose
    .family<DeviceMapFileMetadata, ({String path, String sourceId})>((ref, file) async {
      final extension = p.extension(file.path).toLowerCase();
      final reader = extension == '.mbtiles' ? ref.read(mbtilesExtentReaderProvider) : null;
      final stat = await File(file.path).stat();
      final modified = stat.type == FileSystemEntityType.notFound ? null : stat.modified;
      if (reader != null) {
        final extent = await reader.read(file.path);
        return DeviceMapFileMetadata(modified: modified, extent: extent);
      }
      if (extension == '.kmz' || extension == '.kml') {
        try {
          // Imported layers use the position of the overlay in draw order.
          final index = file.sourceId.startsWith('local-${MapFileTransfer.installedPrefix}')
              ? int.tryParse(file.sourceId.split('-').last)
              : null;
          final path = file.path;
          final overlays = await Isolate.run(() => KmlOverlayParser.readMetadata(path));
          final position = index ?? 0;
          if (position >= 0 && position < overlays.length) {
            final overlay = overlays[position];
            return DeviceMapFileMetadata(
              modified: modified,
              author: overlay.author,
              imageHref: overlay.href,
              binding: overlay.binding,
            );
          }
        } on Exception {
          // The source may be unavailable; still show fields from the catalog.
        }
      }
      return DeviceMapFileMetadata(modified: modified);
    });
