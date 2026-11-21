import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Resolves Android's application-owned media directory without guessing a package or volume.
/// This does not switch the live workspace or start migration.
class WorkspaceMediaRoot {
  const WorkspaceMediaRoot({MethodChannel channel = const MethodChannel('sabyrmap/storage')}) : _channel = channel;

  final MethodChannel _channel;

  Future<String> resolve() async {
    final value = await _channel.invokeMethod<String>('externalMediaRoot');
    if (value == null || value.trim().isEmpty || !p.isAbsolute(value)) {
      throw const FileSystemException('Application media directory is unavailable');
    }
    return p.normalize(value);
  }
}
