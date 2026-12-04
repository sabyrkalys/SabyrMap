import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_text_scaler.dart';
import '../../theme/app_theme.dart';
import '../../widgets/quick_entrance.dart';

/// Android uses the system toast position, independently of dialog geometry.
/// The overlay fallback also leaves the dialog, focus and scroll mounted.
class CopyFeedback {
  static const channel = MethodChannel('sabyrmap/copy_feedback');
  OverlayEntry? _entry;
  Timer? _timer;
  bool _disposed = false;

  Future<void> show(BuildContext context, String message) async {
    try {
      await channel.invokeMethod<void>('show', message);
      return;
    } on MissingPluginException {
      // Desktop and host previews have no Android toast implementation.
    } on PlatformException {
      // Copy succeeded even if the native feedback is unavailable.
    }
    if (_disposed || !context.mounted) return;
    _clear();
    _entry = OverlayEntry(
      builder: (context) => Positioned(
        left: 16,
        right: 16,
        bottom: 112 + MediaQuery.viewInsetsOf(context).bottom,
        child: IgnorePointer(
          child: Center(
            child: QuickEntrance(
              child: Material(
                key: const Key('copy_coordinates_notice'),
                color: const Color(0xFF424242),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: appFontFamily,
                      fontFamilyFallback: appFontFamilyFallback,
                      fontSize: 16 / AppTextScaler.factor,
                      color: Colors.white,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    _timer = Timer(const Duration(seconds: 2), _clear);
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  void dispose() {
    _disposed = true;
    _clear();
  }
}
