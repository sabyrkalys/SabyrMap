import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../../icons/icon_library_scanner.dart';
import '../../../mediafile/mediafile_subfolders.dart';
import '../../../storage/storage_service.dart';
import '../../models/landmark_metadata.dart';
import '../../models/landmark_object.dart';

/// Resolves icon references from any importer against the existing library.
/// Embedded assets are kept under a content-based name so equal source names
/// can coexist and a repeat import reuses the already stored icon.
class ImportIcons {
  ImportIcons(this._storage, this._embedded);

  final StorageService _storage;
  final Map<String, Uint8List> _embedded;
  final _resolved = <String, Future<String?>>{};
  late final _library = IconLibraryScanner(paths: () async => _storage.paths).scan();

  Future<LandmarkObject> bind(LandmarkObject object) async {
    final metadata = object.userMetadata;
    final reference = metadata.iconId;
    if (reference == null || metadata.userIcon != null) return object;
    final id = await _resolved.putIfAbsent(reference, () => _resolve(reference));
    return id == null ? object : object.withUserMetadata(metadata.withEntries({LandmarkMetadata.userIconKey: id}));
  }

  Future<String?> _resolve(String reference) async {
    final url = Uri.tryParse(reference);
    final decoded = url == null ? reference : url.pathSegments.join('/');
    final base = p.posix.basename(decoded).toLowerCase();
    final stem = p.posix.basenameWithoutExtension(base);
    if (stem.isEmpty) return null;
    final assets = await _library;
    final matching = assets
        .where(
          (icon) =>
              p.posix.basename(icon.fileName).toLowerCase() == base ||
              (p.posix.extension(base).isEmpty && icon.displayName.toLowerCase() == stem),
        )
        .toList();
    final original = _embedded[reference];
    if (original == null) {
      return matching.where((icon) => icon.fileName == decoded).firstOrNull?.fileName ??
          (matching.length == 1 ? matching.single.fileName : null);
    }

    final extension = p.posix.extension(base);
    final bytes = extension == '.svg' ? _sanitizeSvg(original) : original;
    if (bytes == null) return null;
    final digest = sha256.convert(bytes).toString();
    for (final icon in matching) {
      final file = File(icon.path);
      try {
        if (await file.length() == bytes.length && (await sha256.bind(file.openRead()).first).toString() == digest) {
          return icon.fileName;
        }
      } on FileSystemException {
        // A library file may have been removed while the import runs.
      }
    }
    if (!_supported(bytes, extension)) return matching.length == 1 ? matching.single.fileName : null;
    final legacyId = 'imported/$digest$extension';
    final legacyFile = File(p.join(_storage.paths.appRoot, kCustomTypesSubfolder, legacyId));
    if (await legacyFile.exists()) return legacyId;
    final safeStem = stem.replaceAll(RegExp(r'[^a-z0-9._-]'), '_');
    final id = 'imported/$digest/${safeStem.isEmpty ? 'icon' : safeStem}$extension';
    final file = File(p.join(_storage.paths.appRoot, kCustomTypesSubfolder, id));
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
      await _storage.atomicWriteBytes(file.path, bytes);
    }
    return id;
  }

  static Uint8List? _sanitizeSvg(Uint8List bytes) {
    try {
      final text = utf8.decode(bytes);
      if (RegExp(r'<!ENTITY\b|<!DOCTYPE[^>]*\[', caseSensitive: false).hasMatch(text)) return null;
      final cleaned = text.replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '');
      return Uint8List.fromList(utf8.encode(cleaned));
    } on FormatException {
      return null;
    }
  }

  static bool _supported(Uint8List bytes, String extension) {
    if (extension == '.png') {
      const signature = [137, 80, 78, 71, 13, 10, 26, 10];
      return bytes.length >= signature.length && signature.indexed.every((v) => bytes[v.$1] == v.$2);
    }
    if (extension == '.jpg' || extension == '.jpeg') {
      return bytes.length >= 3 && bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255;
    }
    if (extension != '.svg') return false;
    try {
      final text = utf8.decode(bytes);
      if (text.toLowerCase().contains('<!doctype')) return false;
      final svg = XmlDocument.parse(text).rootElement;
      return svg.localName == 'svg' &&
          svg.descendantElements.every((node) {
            if (const {'script', 'foreignObject'}.contains(node.localName)) return false;
            return node.attributes.every(
              (attr) =>
                  !attr.localName.toLowerCase().startsWith('on') &&
                  (attr.localName != 'href' || attr.value.startsWith('#')),
            );
          });
    } on Exception {
      return false;
    }
  }
}
