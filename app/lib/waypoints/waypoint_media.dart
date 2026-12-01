import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../share/landmark_documents.dart';

const _channel = MethodChannel('sabyrmap/waypoint_media');

Future<Uint8List?> captureWaypointMedia(BuildContext context, {required bool photo}) async {
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (photo) return await _channel.invokeMethod<Uint8List>('takePhoto');
    await _channel.invokeMethod<void>('startRecording');
    var save = false;
    try {
      if (context.mounted) {
        save =
            await showDialog<bool>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _RecordingDialog(t: t),
            ) ??
            false;
      }
      if (save) return await _channel.invokeMethod<Uint8List>('finishRecording');
      return null;
    } finally {
      if (!save) await _channel.invokeMethod<void>('discardRecording');
    }
  } on PlatformException catch (error) {
    if (messenger.mounted) {
      final message = error.code == 'permission_denied'
          ? (photo ? t.waypointCameraPermission : t.waypointMicrophonePermission)
          : (photo ? t.waypointPhotoFailed : t.waypointAudioFailed);
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  } on MissingPluginException {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(photo ? t.waypointPhotoFailed : t.waypointAudioFailed)));
    }
  }
  return null;
}

class _RecordingDialog extends StatefulWidget {
  const _RecordingDialog({required this.t});

  final AppLocalizations t;

  @override
  State<_RecordingDialog> createState() => _RecordingDialogState();
}

class _RecordingDialogState extends State<_RecordingDialog> {
  static const _limit = Duration(minutes: 5);
  final _elapsed = Stopwatch();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _elapsed.start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_elapsed.elapsed >= _limit && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _elapsed.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = _elapsed.elapsed;
    final minutes = time.inMinutes.toString().padLeft(2, '0');
    final seconds = (time.inSeconds % 60).toString().padLeft(2, '0');
    return AlertDialog(
      title: Text(widget.t.waypointRecording),
      content: Text('$minutes:$seconds', style: Theme.of(context).textTheme.headlineSmall),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(widget.t.cancel)),
        TextButton(
          onPressed: time.inSeconds > 0 ? () => Navigator.of(context).pop(true) : null,
          child: Text(widget.t.waypointFinishRecording),
        ),
      ],
    );
  }
}

Future<void> openWaypointPhoto(BuildContext context, Uint8List bytes) async {
  try {
    await LandmarkDocuments.openWaypointPhoto(bytes);
  } on MissingPluginException {
    if (context.mounted) await showWaypointPhoto(context, bytes);
  } on PlatformException {
    if (!context.mounted) return;
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.waypointPhotoOpenFailed)));
  }
}

Future<void> showWaypointPhoto(BuildContext context, Uint8List bytes) {
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 720, maxHeight: constraints.maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: InteractiveViewer(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Text(t.waypointPhotoFailed),
                  ),
                ),
              ),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.close)),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> showWaypointAudio(BuildContext context, Uint8List bytes) {
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  return showDialog<void>(
    context: context,
    builder: (_) => _PlaybackDialog(t: t, bytes: bytes),
  );
}

class _PlaybackDialog extends StatefulWidget {
  const _PlaybackDialog({required this.t, required this.bytes});

  final AppLocalizations t;
  final Uint8List bytes;

  @override
  State<_PlaybackDialog> createState() => _PlaybackDialogState();
}

class _PlaybackDialogState extends State<_PlaybackDialog> {
  bool _playing = false;
  bool _failed = false;

  Future<void> _stop() async {
    try {
      await _channel.invokeMethod<void>('stopPlayback');
    } on PlatformException {
      // A prior playback error may already have released the player.
    } on MissingPluginException {
      // There is no player to stop.
    }
  }

  Future<void> _play() async {
    setState(() {
      _playing = true;
      _failed = false;
    });
    try {
      await _channel.invokeMethod<void>('playAudio', widget.bytes);
    } on PlatformException {
      _failed = true;
    } on MissingPluginException {
      _failed = true;
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  void dispose() {
    if (_playing) unawaited(_stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.t.longPressAudio),
    content: _failed ? Text(widget.t.waypointPlaybackFailed) : null,
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(widget.t.close)),
      TextButton.icon(
        onPressed: _playing ? _stop : _play,
        icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
        label: Text(_playing ? widget.t.waypointStopAudio : widget.t.waypointPlayAudio),
      ),
    ],
  );
}
