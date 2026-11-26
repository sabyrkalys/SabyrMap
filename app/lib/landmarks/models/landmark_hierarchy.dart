import 'dart:convert';

/// Folder structure of an imported document. References are indexes in its
/// LDK object list so the existing map, index and editing code can use them.
sealed class LandmarkTreeEntry {
  const LandmarkTreeEntry();
  Object toJson();
  LandmarkTreeEntry? remap(Map<int, int> indexes);

  static LandmarkTreeEntry fromJson(Object? value, [int depth = 0]) {
    if (depth > LandmarkTreeFolder.maxDepth) throw const FormatException('Слишком много уровней вложенности');
    if (value is int && value >= 0) return LandmarkTreeItem(value);
    if (value is! Map<String, dynamic> || value['children'] is! List) {
      throw const FormatException('Повреждена структура папок');
    }
    final title = value['name'];
    final description = value['description'];
    return LandmarkTreeFolder(
      name: title is String ? title : null,
      description: description is String ? description : null,
      children: [for (final child in value['children'] as List<dynamic>) fromJson(child, depth + 1)],
    );
  }
}

final class LandmarkTreeItem extends LandmarkTreeEntry {
  const LandmarkTreeItem(this.index);
  final int index;

  @override
  int toJson() => index;

  @override
  LandmarkTreeItem? remap(Map<int, int> indexes) {
    final next = indexes[index];
    return next == null ? null : LandmarkTreeItem(next);
  }
}

final class LandmarkTreeFolder extends LandmarkTreeEntry {
  const LandmarkTreeFolder({this.name, this.description, this.children = const []});
  final String? name;
  final String? description;
  final List<LandmarkTreeEntry> children;

  static const metadataKey = 'import_folder_tree';
  static const maxDepth = 64;

  static LandmarkTreeFolder? decode(String? value) {
    if (value == null) return null;
    try {
      return switch (LandmarkTreeEntry.fromJson(jsonDecode(value))) {
        LandmarkTreeFolder folder => folder,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  @override
  Map<String, Object?> toJson() => {
    if (name != null) 'name': name,
    if (description != null) 'description': description,
    'children': [for (final child in children) child.toJson()],
  };

  @override
  LandmarkTreeFolder remap(Map<int, int> indexes) => LandmarkTreeFolder(
    name: name,
    description: description,
    children: [
      for (final child in children)
        if (child.remap(indexes) case final mapped?) mapped,
    ],
  );
}
