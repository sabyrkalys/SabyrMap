import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'settings_model.dart';
import 'settings_service.dart';

/// Delivers styles in order while retaining only the most recent pending update.
class TargetLineStyleBridge {
  TargetLineStyleBridge(this.settings, {MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('app/target_line') {
    settings.addListener(_changed);
    _changed();
  }

  final SettingsService settings;
  final MethodChannel _channel;
  TargetLineSettings? _pending;
  bool _sending = false;
  bool _disposed = false;

  void _changed() {
    _pending = settings.value.line;
    if (!_sending) unawaited(_send());
  }

  Future<void> _send() async {
    _sending = true;
    while (!_disposed && _pending != null) {
      final style = _pending!;
      _pending = null;
      try {
        await _channel.invokeMethod<void>('updateStyle', style.toJson());
        await _channel.invokeMethod<void>('setVisible', style.visible);
      } on MissingPluginException {
        // The Android map bridge is not present on other platforms.
      } on PlatformException catch (error) {
        developer.log('Cannot update target-line style', name: 'SabyrMap.Settings', level: 1000, error: error);
      }
    }
    _sending = false;
  }

  void dispose() {
    _disposed = true;
    _pending = null;
    settings.removeListener(_changed);
  }
}

final targetLineStyleBridgeProvider = Provider<TargetLineStyleBridge>((ref) {
  final bridge = TargetLineStyleBridge(ref.watch(settingsServiceProvider));
  ref.onDispose(bridge.dispose);
  return bridge;
});
