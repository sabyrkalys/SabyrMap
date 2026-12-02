import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'share_service.dart';
import 'share_target.dart';

class ExportFileTooLargeException implements Exception {}

class LandmarkDocuments extends ShareService {
  const LandmarkDocuments();

  static const _channel = MethodChannel('sabyrmap/landmark_documents');

  /// Read the published document, including a SAF destination without a path.
  static Future<Uint8List> readExport(String path, {String? contentUri, required int maxBytes}) async {
    if (contentUri != null) {
      try {
        final bytes = await _channel.invokeMethod<Uint8List>('readExport', {'uri': contentUri, 'maxBytes': maxBytes});
        if (bytes == null) throw const FileSystemException('Export unavailable');
        if (bytes.length > maxBytes) throw ExportFileTooLargeException();
        return bytes;
      } on PlatformException catch (error) {
        if (error.code == 'export_too_large') throw ExportFileTooLargeException();
        rethrow;
      }
    }
    final builder = BytesBuilder();
    await for (final chunk in File(path).openRead()) {
      if (builder.length + chunk.length > maxBytes) throw ExportFileTooLargeException();
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static Future<({String path, String name, bool temporary})?> pick({String? folder}) async {
    if (Platform.isAndroid) {
      final picked = await _channel.invokeMapMethod<String, String>('pick', {'folder': folder});
      if (picked == null) return null;
      return (path: picked['path']!, name: picked['name']!, temporary: true);
    }
    final picked = (await FilePicker.pickFiles(initialDirectory: folder))?.files.firstOrNull;
    final path = picked?.path;
    return path == null ? null : (path: path, name: picked!.name, temporary: false);
  }

  static Future<({String name, String? path, String? uri})?> pickMap({String? folder}) async {
    if (Platform.isAndroid) {
      final picked = await _channel.invokeMapMethod<String, String>('pick', {'folder': folder, 'maps': true});
      return picked == null ? null : (name: picked['name']!, path: picked['originalPath'], uri: picked['uri']!);
    }
    final result = await pick(folder: folder);
    return result == null ? null : (name: result.name, path: result.path, uri: null);
  }

  static Future<String> copyPickedMap(String uri, {int? maxBytes}) async =>
      (await _channel.invokeMethod<String>('copyPickedMap', {'uri': uri, 'maxBytes': ?maxBytes}))!;

  static Future<String?> downloadsDirectory() => _channel.invokeMethod<String>('downloadsDirectory');

  static Future<void> openFolderInFiles(String folder) =>
      _channel.invokeMethod<void>('openFolderInFiles', {'folder': folder});

  static Future<String?> sharedMediaDirectory() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('sharedMediaDirectory');
  }

  static Future<({String path, String uri})?> publishExport(
    String path, {
    String? filename,
    bool maps = false,
    bool orthophotos = false,
  }) async {
    final saved = await _channel.invokeMapMethod<String, String>('publishExport', {
      'path': path,
      'mimeType': mimeTypeFor(filename ?? path),
      if (filename != null) 'filename': filename,
      if (maps) 'maps': true,
      if (orthophotos) 'orthophotos': true,
    });
    return saved == null ? null : (path: saved['path']!, uri: saved['uri']!);
  }

  static Future<({String path, String uri})?> exportLandmarks(String path, {required bool chooseLocation}) async {
    final saved = await _channel.invokeMapMethod<String, String>('exportLandmarks', {
      'path': path,
      'mimeType': mimeTypeFor(path),
      'chooseLocation': chooseLocation,
    });
    return saved == null ? null : (path: saved['path']!, uri: saved['uri']!);
  }

  static String mimeTypeFor(String path) => switch (p.extension(path).toLowerCase()) {
    '.gpx' => 'application/gpx+xml',
    '.kml' => 'application/vnd.google-earth.kml+xml',
    '.kmz' => 'application/vnd.google-earth.kmz',
    '.dxf' => 'image/vnd.dxf',
    '.csv' => 'text/csv',
    '.tsv' => 'text/tab-separated-values',
    '.json' => 'application/json',
    '.m4a' => 'audio/mp4',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.bmp' => 'image/bmp',
    '.svg' => 'image/svg+xml',
    _ => 'application/octet-stream',
  };

  static Future<void> open(String path, {String? contentUri, bool chooser = false}) => _channel.invokeMethod<void>(
    'open',
    {'path': path, 'mimeType': mimeTypeFor(path), 'contentUri': contentUri, if (chooser) 'chooser': true},
  );

  static Future<void> openWaypointPhoto(Uint8List bytes) =>
      _channel.invokeMethod<void>('openWaypointPhoto', {'bytes': bytes});

  static Future<void> openMapLink(Uri uri, {bool chooser = false}) =>
      _channel.invokeMethod<void>('openMapLink', {'uri': uri.toString(), 'chooser': chooser});

  static Future<void> shareDocument(String path, String contentUri) =>
      _channel.invokeMethod<void>('share', {'path': path, 'mimeType': mimeTypeFor(path), 'contentUri': contentUri});

  @override
  Future<void> shareFile(String path, {ShareTarget target = ShareTarget.system, String? mimeType, String? message}) =>
      _channel.invokeMethod<void>('share', {
        'path': path,
        'mimeType': mimeType ?? mimeTypeFor(path),
        'message': message,
      });

  @override
  Future<void> shareText(String text, {ShareTarget target = ShareTarget.system}) =>
      _channel.invokeMethod<void>('shareText', {'text': text});
}
