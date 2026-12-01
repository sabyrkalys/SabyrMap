import 'package:flutter/services.dart';

class ApexAssetFile {
  const ApexAssetFile._(this.name, this.size);

  static final _pattern = RegExp(r'^[a-f0-9]{24}-[^/\\\x00-\x1f\x7f]+\.(kml|kmz|gpx)$', caseSensitive: false);

  final String name;
  final int? size;

  String get displayName => name.substring(25);

  factory ApexAssetFile.fromMessage(Object? message) {
    if (message is Map) {
      final name = message['name'];
      final size = message['size'];
      if (name is String &&
          name.length <= 255 &&
          _pattern.hasMatch(name) &&
          (size == null || (size is int && size >= 0))) {
        return ApexAssetFile._(name, size as int?);
      }
    }
    throw const FormatException('Некорректный файл Apex');
  }
}

/// Android access is per validated Apex subject and never exposes a filesystem path.
class ApexSyncFolder {
  const ApexSyncFolder({MethodChannel channel = const MethodChannel('sabyrmap/apex_sync_folder')}) : _channel = channel;

  final MethodChannel _channel;

  Future<bool> select(String subject) async =>
      await _channel.invokeMethod<bool>('select', {'subject': subject}) ?? false;

  Future<bool> isAvailable(String subject) async =>
      await _channel.invokeMethod<bool>('status', {'subject': subject}) ?? false;

  Future<({int count, bool truncated})> scan(String subject) async {
    final result = await _channel.invokeMapMethod<String, dynamic>('scan', {'subject': subject});
    if (result == null || result['count'] is! int || result['truncated'] is! bool) {
      throw const FormatException('Некорректный ответ при проверке папки');
    }
    return (count: result['count'] as int, truncated: result['truncated'] as bool);
  }

  static const _maxAssetBytes = 1024 * 1024;

  Future<({List<ApexAssetFile> files, bool truncated})> listAssets(String subject, String projectId) async {
    final result = await _channel.invokeMapMethod<String, dynamic>('listAssets', {
      'subject': subject,
      'projectId': projectId,
    });
    final files = result?['files'];
    final truncated = result?['truncated'];
    if (files is! List || truncated is! bool) throw const FormatException('Некорректный список файлов Apex');
    return (files: files.map(ApexAssetFile.fromMessage).toList(growable: false), truncated: truncated);
  }

  Future<Uint8List> readAsset(String subject, String projectId, ApexAssetFile file) async {
    final size = file.size;
    if (size != null && (size == 0 || size > _maxAssetBytes)) {
      throw const FormatException('Недопустимый размер файла Apex');
    }
    final bytes = await _channel.invokeMethod<Uint8List>('readAsset', {
      'subject': subject,
      'projectId': projectId,
      'name': file.name,
    });
    if (bytes == null || bytes.isEmpty || bytes.length > _maxAssetBytes) {
      throw const FormatException('Недопустимый размер файла Apex');
    }
    return bytes;
  }
}
