import 'dart:typed_data';

import '../../models/landmark_hierarchy.dart';
import '../../models/landmark_object.dart';

class ImportDocument {
  const ImportDocument(this.objects, {this.tree, this.icons = const {}});

  final List<LandmarkObject> objects;
  final LandmarkTreeFolder? tree;

  /// Icon files from the same archive, keyed by the source's icon reference.
  final Map<String, Uint8List> icons;
}
