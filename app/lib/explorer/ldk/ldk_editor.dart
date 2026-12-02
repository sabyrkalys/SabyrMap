import 'dart:convert';

import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:app/landmarks/services/landmark_services.dart';

LandmarkTreeFolder ldkRoot(LdkFileObject file) =>
    file.folderTree ?? LandmarkTreeFolder(children: [for (final (i, _) in file.objects.indexed) LandmarkTreeItem(i)]);

LandmarkTreeEntry? ldkEntry(LandmarkTreeFolder root, List<int> address) {
  LandmarkTreeEntry? entry = root;
  for (final step in address) {
    entry = switch (entry) {
      LandmarkTreeFolder(:final children) => children.elementAtOrNull(step),
      _ => null,
    };
  }
  return entry;
}

Iterable<int> ldkIndexes(LandmarkTreeEntry entry) sync* {
  switch (entry) {
    case LandmarkTreeItem(:final index):
      yield index;
    case LandmarkTreeFolder(:final children):
      for (final child in children) {
        yield* ldkIndexes(child);
      }
  }
}

LandmarkTreeFolder _change(
  LandmarkTreeFolder folder,
  List<int> address,
  LandmarkTreeEntry? Function(LandmarkTreeEntry) change,
) {
  if (address.isEmpty) return change(folder) as LandmarkTreeFolder;
  final children = [...folder.children];
  final index = address.first;
  final old = children[index];
  final next = address.length == 1 ? change(old) : _change(old as LandmarkTreeFolder, address.sublist(1), change);
  if (next == null) {
    children.removeAt(index);
  } else {
    children[index] = next;
  }
  return ldkWithChildren(folder, children);
}

LandmarkTreeFolder ldkWithChildren(LandmarkTreeFolder folder, List<LandmarkTreeEntry> children) =>
    LandmarkTreeFolder(name: folder.name, description: folder.description, children: children);

class LdkEditor {
  const LdkEditor(this.services, this.path, this.file);

  final LandmarkServices services;
  final String path;
  final LdkFileObject file;

  Future<void> appendFolder(List<int> address, String name) =>
      _append(address, LandmarkTreeFolder(name: name), file.objects);

  Future<void> appendObject(List<int> address, LandmarkObject object) =>
      _append(address, LandmarkTreeItem(file.objects.length), [...file.objects, object]);

  Future<void> paste(List<int> address, LandmarkTreeEntry entry, Map<int, LandmarkObject> contents) {
    final indexes = {for (final (i, old) in contents.keys.indexed) old: file.objects.length + i};
    final copy = entry.remap(indexes);
    if (copy == null) return Future.value();
    return _append(address, copy, [...file.objects, ...contents.values]);
  }

  Future<void> move(List<int> source, List<int> destination) {
    if (source.isEmpty || _startsWith(destination, source)) {
      throw const FormatException('Нельзя переместить папку внутрь неё самой');
    }
    final root = ldkRoot(file);
    final entry = ldkEntry(root, source);
    if (entry == null) throw const FormatException('Объект больше не найден');
    final inserted = _change(root, destination, (group) {
      final folder = group as LandmarkTreeFolder;
      return ldkWithChildren(folder, [...folder.children, entry]);
    });
    return _save(_change(inserted, source, (_) => null), file.objects);
  }

  static bool _startsWith(List<int> address, List<int> prefix) =>
      address.length >= prefix.length && prefix.indexed.every((step) => address[step.$1] == step.$2);

  Future<void> _append(List<int> address, LandmarkTreeEntry entry, List<LandmarkObject> objects) => _save(
    _change(ldkRoot(file), address, (group) {
      final folder = group as LandmarkTreeFolder;
      return ldkWithChildren(folder, [...folder.children, entry]);
    }),
    objects,
  );

  Future<void> updateFolder(List<int> address, String? name, String? description) => _save(
    _change(ldkRoot(file), address, (entry) {
      final folder = entry as LandmarkTreeFolder;
      return LandmarkTreeFolder(name: name, description: description, children: folder.children);
    }),
    file.objects,
  );

  Future<void> updateObject(int index, LandmarkMetadata metadata) {
    final objects = [...file.objects];
    objects[index] = objects[index].withUserMetadata(metadata);
    return _save(file.folderTree, objects);
  }

  Future<void> replaceObject(int index, LandmarkObject object) {
    final objects = [...file.objects];
    if (objects[index].type != object.type) throw ArgumentError('Object type must stay the same');
    objects[index] = object;
    return _save(file.folderTree, objects);
  }

  Future<void> delete(List<int> address) async {
    final tree = _change(ldkRoot(file), address, (_) => null);
    await _removeUnreferenced(tree);
  }

  Future<void> deleteItems(List<int> address, Set<int> removed) async {
    final tree = _change(ldkRoot(file), address, (entry) {
      final folder = entry as LandmarkTreeFolder;
      return ldkWithChildren(folder, [
        for (final child in folder.children)
          if (child is! LandmarkTreeItem || !removed.contains(child.index)) child,
      ]);
    });
    await _removeUnreferenced(tree);
  }

  Future<void> setItemsColor(Set<int> indexes, int color) {
    final objects = [...file.objects];
    for (final index in indexes) {
      final object = objects[index];
      objects[index] = object.withUserMetadata(object.userMetadata.withEntries({LandmarkMetadata.colorKey: color}));
    }
    return _save(file.folderTree, objects);
  }

  Future<void> _removeUnreferenced(LandmarkTreeFolder tree) async {
    final retained = ldkIndexes(tree).toSet();
    final indexes = <int, int>{};
    final objects = <LandmarkObject>[];
    for (final (i, object) in file.objects.indexed) {
      if (!retained.contains(i)) continue;
      indexes[i] = objects.length;
      objects.add(object);
    }
    await _save(tree.remap(indexes), objects);
    services.onScreen.remap(List.generate(file.objects.length, (i) => LandmarkItem.nestedPath(path, i)), {
      for (final item in indexes.entries)
        LandmarkItem.nestedPath(path, item.key): LandmarkItem.nestedPath(path, item.value),
    });
  }

  static void _checkDepth(LandmarkTreeEntry entry, int depth) {
    if (depth > LandmarkTreeFolder.maxDepth) throw const FormatException('Достигнут предел вложенности папок');
    if (entry case LandmarkTreeFolder(:final children)) {
      for (final child in children) {
        _checkDepth(child, depth + 1);
      }
    }
  }

  Future<void> _save(LandmarkTreeFolder? tree, List<LandmarkObject> objects) {
    if (tree != null) _checkDepth(tree, 0);
    // The source fingerprint describes the state immediately after import.
    // Keeping it allows the import flow to find edited copies of the document.
    final metadata = tree == null
        ? file.technicalMetadata
        : file.technicalMetadata.withEntries({LandmarkTreeFolder.metadataKey: jsonEncode(tree.toJson())});
    return services.repository.update(
      path,
      LandmarkFile.of(LdkFileObject(userMetadata: file.userMetadata, technicalMetadata: metadata, objects: objects)),
      expected: LandmarkFile.of(file),
    );
  }
}
