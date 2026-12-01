import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../models/landmark_file.dart';
import '../../../services/landmark_services.dart';
import '../../import/import_icons.dart';
import 'alpine_ldk_reader.dart';

/// Reads attachments from installed AlpineQuest media directories when they
/// are accessible. The original LDK keeps references instead of file bytes.
Future<void> resolveAlpineAttachments(AlpineLdkReader reader, LandmarkServices services) async {
  final media = Directory(p.dirname(services.paths.appRoot));
  final pictureRoots = <Directory>[];
  final iconRoots = <Directory>[];
  try {
    if (await media.exists()) {
      await for (final entry in media.list(followLinks: false)) {
        if (entry is! Directory) continue;
        final pictures = Directory(p.join(entry.path, 'AlpineQuest Pictures'));
        final icons = Directory(p.join(entry.path, 'AlpineQuest Icons'));
        if (await pictures.exists()) pictureRoots.add(pictures);
        if (await icons.exists()) iconRoots.add(icons);
      }
    }
  } on FileSystemException {
    // Missing or inaccessible sidecars are reported below.
  }

  for (final entry in reader.pictures.entries) {
    Uint8List? picture;
    final reference = p.posix.normalize(entry.value.replaceAll('\\', '/'));
    if (!p.posix.isAbsolute(reference) && reference != '..' && !reference.startsWith('../')) {
      for (final root in pictureRoots) {
        final file = File(p.joinAll([root.path, ...p.posix.split(reference)]));
        try {
          if (await file.exists() && await file.length() <= 12 * 1024 * 1024) {
            picture = await file.readAsBytes();
            break;
          }
        } on FileSystemException {
          continue;
        }
      }
    }
    if (picture == null) {
      reader.warnings.add('Фото хранится отдельно от LDK и не было импортировано');
      continue;
    }
    final object = reader.objects[entry.key];
    reader.objects[entry.key] = object.withUserMetadata(
      object.userMetadata.withEntries({LandmarkMetadata.waypointPhotoKey: picture}),
    );
  }

  String iconName(String value) {
    final basename = p.posix.basename(value).toLowerCase();
    final extension = p.posix.extension(basename);
    return const {'.svg', '.png', '.jpg', '.jpeg'}.contains(extension)
        ? p.posix.basenameWithoutExtension(basename)
        : basename;
  }

  final wanted = reader.icons.values.map(iconName).toSet();
  final matches = <String, List<File>>{};
  for (final root in iconRoots) {
    try {
      await for (final entry in root.list(recursive: true, followLinks: false)) {
        if (entry is! File) continue;
        final extension = p.extension(entry.path).toLowerCase();
        if (!const {'.svg', '.png', '.jpg', '.jpeg'}.contains(extension)) continue;
        final name = p.basenameWithoutExtension(entry.path).toLowerCase();
        if (wanted.contains(name)) (matches[name] ??= []).add(entry);
      }
    } on FileSystemException {
      continue;
    }
  }
  for (final entry in reader.icons.entries) {
    final files = matches[iconName(entry.value)] ?? const <File>[];
    if (files.length != 1) {
      final bound = await ImportIcons(services.storage, const {}).bind(reader.objects[entry.key]);
      if (bound.userMetadata.userIcon != null) {
        reader.objects[entry.key] = bound;
      } else {
        reader.warnings.add('Значок хранится отдельно от LDK и не был импортирован');
      }
      continue;
    }
    try {
      final file = files.single;
      if (await file.length() > 512 * 1024) throw const FormatException('Значок слишком большой');
      final reference = 'icon${p.extension(file.path).toLowerCase()}';
      final object = reader.objects[entry.key];
      final prepared = object.withUserMetadata(object.userMetadata.withEntries({LandmarkMetadata.iconKey: reference}));
      final bound = await ImportIcons(services.storage, {reference: await file.readAsBytes()}).bind(prepared);
      if (bound.userMetadata.userIcon == null) throw const FormatException('Неподдерживаемый значок');
      reader.objects[entry.key] = bound.withUserMetadata(
        bound.userMetadata.withEntries({LandmarkMetadata.iconKey: entry.value}),
      );
    } on Exception {
      reader.warnings.add('Значок хранится отдельно от LDK и не был импортирован');
    }
  }
}

/// Applies files explicitly selected through the system file picker.
Future<List<String>> attachSelectedAlpineFiles(
  String path,
  LandmarkServices services,
  Map<String, Uint8List> selected,
) async {
  final file = await services.repository.load(path);
  final group = file.content;
  if (group is! LdkFileObject) throw const FormatException('Файл меток изменился');
  final byName = <String, Uint8List>{};
  for (final entry in selected.entries) {
    byName[p.basename(entry.key).toLowerCase()] = entry.value;
  }

  final objects = <LandmarkObject>[];
  final warnings = <String>[];
  for (final original in group.objects) {
    var object = original;
    final picture = object.userMetadata.entries[AlpineLdkReader.pictureReferenceKey];
    if (picture is String && object.userMetadata.waypointPhoto == null) {
      final name = p.posix.basename(picture.replaceAll('\\', '/')).toLowerCase();
      final bytes = byName[name];
      if (bytes == null || bytes.length > 12 * 1024 * 1024) {
        warnings.add('Фото хранится отдельно от LDK и не было импортировано');
      } else {
        object = object.withUserMetadata(object.userMetadata.withEntries({LandmarkMetadata.waypointPhotoKey: bytes}));
      }
    }
    final icon = object.userMetadata.entries[AlpineLdkReader.iconReferenceKey];
    if (icon is String && object.userMetadata.userIcon == null) {
      final name = p.posix.basename(icon).toLowerCase();
      final matching = byName.entries.where((entry) {
        final extension = p.extension(entry.key);
        return const {'.svg', '.png', '.jpg', '.jpeg'}.contains(extension) &&
            (entry.key == name || p.basenameWithoutExtension(entry.key) == name);
      }).toList();
      if (matching.length == 1 && matching.single.value.length <= 512 * 1024) {
        final selectedIcon = matching.single;
        final prepared = object.withUserMetadata(
          object.userMetadata.withEntries({LandmarkMetadata.iconKey: selectedIcon.key}),
        );
        final bound = await ImportIcons(services.storage, {selectedIcon.key: selectedIcon.value}).bind(prepared);
        object = bound.withUserMetadata(bound.userMetadata.withEntries({LandmarkMetadata.iconKey: icon}));
      }
      if (object.userMetadata.userIcon == null) {
        warnings.add('Значок хранится отдельно от LDK и не был импортирован');
      }
    }
    objects.add(object);
  }
  final replacement = LdkFileObject(
    userMetadata: group.userMetadata,
    technicalMetadata: group.technicalMetadata,
    objects: objects,
  );
  await services.repository.update(path, LandmarkFile.of(replacement), expected: file);
  return warnings.toSet().toList();
}
