import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Shared thresholds for all raw-pointer map gestures.
class GestureConfig {
  const GestureConfig({
    this.touchSlop = 8,
    this.doubleTapTimeout = const Duration(milliseconds: 260),
    this.doubleTapSlop = 36,
    this.longPressTimeout = const Duration(milliseconds: 450),
    this.quickZoomSensitivity = .015,
    this.flingFriction = 4.2,
    this.minFlingVelocity = 120,
    this.maxFlingVelocity = 4500,
    this.stopFlingVelocity = 20,
    this.minimumSpan = 1,
    this.rotationArcThreshold = 12,
    this.rotationArcThresholdDuringPinch = 22,
    this.strongPinchDistance = 45,
    this.tiltStartDistance = 14,
    this.tripSwipeDistance = 64,
    this.tiltTolerance = 10,
    this.tiltDegreesPerDp = .4,
    this.targetHitRadius = 32,
  });
  final double touchSlop;
  final Duration doubleTapTimeout;
  final double doubleTapSlop;
  final Duration longPressTimeout;
  final double quickZoomSensitivity;
  final double flingFriction;
  final double minFlingVelocity;
  final double maxFlingVelocity;
  final double stopFlingVelocity;
  final double minimumSpan;
  final double rotationArcThreshold;
  final double rotationArcThresholdDuringPinch;
  final double strongPinchDistance;
  final double tiltStartDistance;
  final double tripSwipeDistance;
  final double tiltTolerance;
  final double tiltDegreesPerDp;
  final double targetHitRadius;
}

enum GestureState {
  idle,
  possibleTap,
  panning,
  fling,
  waitingSecondTap,
  secondTapDown,
  quickZoom,
  twoFingerTransform,
  longPressTriggered,
  measuring,
}

/// When true, two-finger scale and rotation use the screen center.
const bool lockRotationToScreenCenter = true;

/// A screen-space similarity transform, applied from [from] to [to].
class _TouchDelta {
  const _TouchDelta(
    this.from,
    this.to,
    this.scale,
    this.rotation, {
    this.centerLocked = false,
    this.fling = false,
    this.tiltDelta,
  });
  final Offset from;
  final Offset to;
  final double scale;
  final double rotation;
  final bool centerLocked;
  final bool fling;
  final double? tiltDelta;

  // Compose this delta with a later delta, keeping a single pending update.
  _TouchDelta followedBy(_TouchDelta next) {
    if (centerLocked) return next;
    final delta = to - next.from;
    final c = math.cos(next.rotation);
    final s = math.sin(next.rotation);
    final rotated = Offset(c * delta.dx - s * delta.dy, s * delta.dx + c * delta.dy);
    final angle = rotation + next.rotation;
    return _TouchDelta(
      from,
      next.to + rotated * next.scale,
      scale * next.scale,
      math.atan2(math.sin(angle), math.cos(angle)),
      centerLocked: centerLocked,
      fling: fling,
    );
  }

  Map<String, Object> toMessage() => {
    'fromX': from.dx,
    'fromY': from.dy,
    'toX': to.dx,
    'toY': to.dy,
    'scale': scale,
    'rotation': rotation,
    'centerLocked': centerLocked,
    if (tiltDelta != null) 'tiltDelta': tiltDelta!,
  };
}

/// Computes one simultaneous transform from the first two active pointers.
class MapTouchTransform extends StatefulWidget {
  const MapTouchTransform({
    super.key,
    required this.child,
    this.lockToScreenCenter = lockRotationToScreenCenter,
    this.pinchZoomEnabled = true,
    this.rotationEnabled = true,
    this.perspectiveEnabled = false,
    this.snapZoom = false,
    this.zoomOutOnSeparateTaps = false,
    this.onTap,
    this.onLongPress,
    this.onLongPressMove,
    this.onLongPressEnd,
    this.onLongPressCancel,
    this.onPanStart,
    this.onTripComputerSwipe,
    this.panAfterLongPress = false,
    this.config = const GestureConfig(),
  });
  final Widget child;
  final bool lockToScreenCenter;
  final bool pinchZoomEnabled;
  final bool rotationEnabled;
  final bool perspectiveEnabled;
  final bool snapZoom;
  final bool zoomOutOnSeparateTaps;
  final ValueChanged<PointerUpEvent>? onTap;
  final ValueChanged<Offset>? onLongPress;
  final ValueChanged<Offset>? onLongPressMove;
  final ValueChanged<Offset>? onLongPressEnd;
  final VoidCallback? onLongPressCancel;
  final VoidCallback? onPanStart;
  final ValueChanged<bool>? onTripComputerSwipe;
  final bool panAfterLongPress;
  final GestureConfig config;

  @override
  State<MapTouchTransform> createState() => _MapTouchTransformState();
}

class MapGestureController extends ChangeNotifier {
  MapGestureController({
    required TickerProvider vsync,
    required this.viewportSize,
    this.onTap,
    this.onLongPress,
    this.onLongPressMove,
    this.onLongPressEnd,
    this.onLongPressCancel,
    this.onPanStart,
    this.onTripComputerSwipe,
    this.panAfterLongPress = false,
    this.lockToScreenCenter = true,
    this.pinchZoomEnabled = true,
    this.rotationEnabled = true,
    this.perspectiveEnabled = false,
    this.snapZoom = false,
    this.zoomOutOnSeparateTaps = false,
    this.config = const GestureConfig(),
  }) {
    _flingTicker = vsync.createTicker(_onFlingTick);
  }

  final Size? Function() viewportSize;
  ValueChanged<PointerUpEvent>? onTap;
  ValueChanged<Offset>? onLongPress;
  ValueChanged<Offset>? onLongPressMove;
  ValueChanged<Offset>? onLongPressEnd;
  VoidCallback? onLongPressCancel;
  VoidCallback? onPanStart;
  ValueChanged<bool>? onTripComputerSwipe;
  bool panAfterLongPress;
  bool lockToScreenCenter;
  bool pinchZoomEnabled;
  bool rotationEnabled;
  bool perspectiveEnabled;
  final GestureConfig config;
  bool _disposed = false;
  GestureState _state = GestureState.idle;
  GestureState get state => _state;
  void _transition(GestureState next) {
    if (_state == next || _disposed) return;
    _state = next;
    notifyListeners();
  }

  static const _channel = MethodChannel('sabyrmap/map');
  final Map<int, Offset> _pointers = {};
  Offset? _midpoint;
  double? _span;
  double? _angle;
  double? _initialSpan;
  Offset? _tiltOrigin;
  double _tiltInitialAngle = 0;
  double? _lastTiltDelta;
  double? _verticalTravel;
  bool _tiltBlocked = false;
  double _totalRotation = 0;
  bool _rotationActivated = false;
  double _rotationOffset = 0;
  double _lastScale = 1;
  double _lastRotation = 0;
  bool _dirty = false;
  bool _frameScheduled = false;
  late final Ticker _flingTicker;
  VelocityTracker? _velocityTracker;
  bool _singleMoved = false;
  Offset _flingVelocity = Offset.zero;
  Duration? _flingLastTick;
  bool _sending = false;
  bool snapZoom;
  bool zoomOutOnSeparateTaps;
  bool _secondTapZoomOut = false;
  bool _changedZoom = false;
  bool _snapPending = false;
  final List<_TouchDelta> _pending = [];
  Timer? _longPressTimer;
  Timer? _singleTapTimer;
  PointerUpEvent? _firstTap;
  Offset? _downPosition;
  Offset? _secondTapOrigin;
  Offset? _longPressOrigin;

  void _send(_TouchDelta update) {
    if (update.scale != 1) _changedZoom = true;
    if (_sending) {
      if (_pending.isNotEmpty &&
          _pending.last.centerLocked == update.centerLocked &&
          _pending.last.fling == update.fling) {
        _pending[_pending.length - 1] = _pending.last.followedBy(update);
      } else {
        _pending.add(update);
      }
      return;
    }
    _dispatch(update);
  }

  Future<void> _dispatch(_TouchDelta update) async {
    _sending = true;
    try {
      await _channel.invokeMethod<void>('transformMapGesture', update.toMessage());
    } on MissingPluginException {
      // The camera bridge exists only on Android.
    } on PlatformException catch (error) {
      debugPrint('Map gesture: $error');
    } finally {
      _sending = false;
      if (!_disposed) {
        if (_pending.isNotEmpty) {
          unawaited(_dispatch(_pending.removeAt(0)));
        } else {
          _finishZoom();
        }
      }
    }
  }

  void _rebase() {
    if (_pointers.length < 2) {
      _midpoint = _pointers.isEmpty ? null : _pointers.values.first;
      _span = null;
      _angle = null;
      _initialSpan = null;
      return;
    }
    final points = _pointers.values.take(2).toList(growable: false);
    final vector = points[1] - points[0];
    final midpoint = (points[0] + points[1]) / 2;
    final span = vector.distance;
    final angle = math.atan2(vector.dy, vector.dx);
    _midpoint = midpoint;
    _span = span;
    _angle = angle;
    _initialSpan = span;
    _resetTilt(midpoint, angle);
    _totalRotation = 0;
    _rotationActivated = false;
    _rotationOffset = 0;
    _lastScale = 1;
    _lastRotation = 0;
  }

  void _resetTilt(Offset midpoint, double angle) {
    _tiltOrigin = midpoint;
    _tiltInitialAngle = angle;
    _lastTiltDelta = null;
    _verticalTravel = null;
    _tiltBlocked = false;
  }

  void updateTransformOptions({required bool pinchZoom, required bool rotation, required bool perspective}) {
    if (_pointers.length >= 2 &&
        (pinchZoomEnabled != pinchZoom || rotationEnabled != rotation || perspectiveEnabled != perspective)) {
      _pending.clear();
      if (!pinchZoom) _changedZoom = false;
      unawaited(_nativeCommand('beginCenterLockedGesture'));
      _rebase();
    }
    pinchZoomEnabled = pinchZoom;
    rotationEnabled = rotation;
    perspectiveEnabled = perspective;
  }

  bool _handleVerticalSwipe(Offset midpoint, double span, double angle, Offset center) {
    final origin = _tiltOrigin;
    final initialSpan = _initialSpan;
    if ((!perspectiveEnabled && onTripComputerSwipe == null) || _tiltBlocked || origin == null || initialSpan == null) {
      return false;
    }
    final movement = midpoint - origin;
    final distance = movement.dy.abs();
    if (_verticalTravel == null) {
      final turn = angle - _tiltInitialAngle;
      final arc = math.atan2(math.sin(turn), math.cos(turn)).abs() * initialSpan / 2;
      if ((span - initialSpan).abs() > config.tiltTolerance ||
          arc > config.tiltTolerance ||
          movement.dx.abs() > math.max(config.tiltTolerance, distance / 2)) {
        _tiltBlocked = true;
        return false;
      }
      if (distance < config.tiltStartDistance || initialSpan < config.minimumSpan) return false;
      _changedZoom = false;
    }
    _verticalTravel = movement.dy;
    if (!perspectiveEnabled) return true;
    final tiltDelta = math.max(0.0, distance - config.tiltStartDistance) * movement.dy.sign * config.tiltDegreesPerDp;
    if (tiltDelta != _lastTiltDelta) {
      _lastTiltDelta = tiltDelta;
      _send(_TouchDelta(center, center, 1, 0, centerLocked: true, tiltDelta: tiltDelta));
    }
    return true;
  }

  Future<void> _nativeCommand(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // The camera bridge exists only on Android.
    } on PlatformException catch (error) {
      debugPrint('Map gesture: $error');
    }
  }

  void _finishZoom() {
    if (_sending || !_snapPending) return;
    _snapPending = false;
    if (snapZoom) unawaited(_nativeCommand('snapMapZoom'));
  }

  void _stopFling() {
    if (_flingTicker.isActive) _flingTicker.stop();
    _flingVelocity = Offset.zero;
    _flingLastTick = null;
    _pending.removeWhere((update) => update.fling);
  }

  void _onFlingTick(Duration elapsed) {
    final previous = _flingLastTick;
    _flingLastTick = elapsed;
    if (previous == null) return;
    final dt = (elapsed - previous).inMicroseconds / 1000000;
    if (dt <= 0) return;
    final decay = math.exp(-config.flingFriction * dt);
    final delta = _flingVelocity * ((1 - decay) / config.flingFriction);
    _flingVelocity *= decay;
    if (delta.distance > 0) _send(_TouchDelta(Offset.zero, delta, 1, 0, fling: true));
    if (_flingVelocity.distance < config.stopFlingVelocity) {
      _stopFling();
      _transition(GestureState.idle);
    }
  }

  void _deliverFirstTap() {
    _singleTapTimer?.cancel();
    _singleTapTimer = null;
    final tap = _firstTap;
    _firstTap = null;
    if (tap != null) onTap?.call(tap);
  }

  void _down(PointerDownEvent event) {
    _stopFling();
    _flush();
    if (_pointers.isEmpty) {
      _changedZoom = false;
      _snapPending = false;
      _pending.clear();
      unawaited(_nativeCommand('cancelMapGestureAnimation'));
      final firstTap = _firstTap;
      final closeToFirst = firstTap != null &&
          (event.localPosition - firstTap.localPosition).distance <= config.doubleTapSlop;
      final isSecond = _state == GestureState.waitingSecondTap && firstTap != null &&
          (closeToFirst || zoomOutOnSeparateTaps);
      if (isSecond) {
        _singleTapTimer?.cancel();
        _singleTapTimer = null;
        _firstTap = null;
        _secondTapOrigin = event.localPosition;
        _secondTapZoomOut = !closeToFirst;
        _pending.clear();
        unawaited(_nativeCommand('beginCenterLockedGesture'));
        _transition(GestureState.secondTapDown);
      } else {
        _deliverFirstTap();
        _downPosition = event.localPosition;
        _transition(GestureState.possibleTap);
        _longPressTimer?.cancel();
        _longPressTimer = Timer(config.longPressTimeout, () {
          if (!_disposed && _state == GestureState.possibleTap && _pointers.length == 1) {
            _transition(GestureState.longPressTriggered);
            _longPressOrigin = _pointers.values.first;
            unawaited(HapticFeedback.mediumImpact());
            onLongPress?.call(_longPressOrigin!);
          }
        });
      }
      _velocityTracker = VelocityTracker.withKind(event.kind)..addPosition(event.timeStamp, event.localPosition);
      _singleMoved = false;
    }
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      if (_longPressOrigin != null) {
        onLongPressCancel?.call();
        _longPressOrigin = null;
      }
      _longPressTimer?.cancel();
      _singleTapTimer?.cancel();
      _singleTapTimer = null;
      _firstTap = null;
      _pending.clear();
      _velocityTracker = null;
      _singleMoved = false;
      unawaited(_nativeCommand('beginCenterLockedGesture'));
      _transition(GestureState.twoFingerTransform);
    }
    _rebase();
  }

  void _move(PointerMoveEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length >= 2) {
      _dirty = true;
      _scheduleFlush();
      return;
    }
    _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
    if (_state == GestureState.longPressTriggered && panAfterLongPress) {
      if (_longPressOrigin != null && (event.localPosition - _longPressOrigin!).distance > 6) {
        _transition(GestureState.panning);
      } else {
        return;
      }
    }
    if (_state == GestureState.longPressTriggered || _state == GestureState.measuring) {
      if (_state == GestureState.measuring ||
          (_longPressOrigin != null && (event.localPosition - _longPressOrigin!).distance > 6)) {
        _transition(GestureState.measuring);
        onLongPressMove?.call(event.localPosition);
      }
      return;
    }
    if (_state == GestureState.possibleTap &&
        _downPosition != null &&
        (event.localPosition - _downPosition!).distance > config.touchSlop) {
      _longPressTimer?.cancel();
      _transition(GestureState.panning);
      onPanStart?.call();
    } else if (_state == GestureState.secondTapDown && _secondTapOrigin != null) {
      final offset = event.localPosition - _secondTapOrigin!;
      if (!_secondTapZoomOut && offset.dy.abs() > config.touchSlop) {
        _transition(GestureState.quickZoom);
      } else if (offset.distance > config.touchSlop) {
        _transition(GestureState.panning);
      }
    }
    if (_state == GestureState.quickZoom && _secondTapOrigin != null) {
      final size = viewportSize();
      if (size != null) {
        final center = Offset(size.width / 2, size.height / 2);
        final dy = event.localPosition.dy - _secondTapOrigin!.dy;
        final scale = math.pow(2, dy * config.quickZoomSensitivity).toDouble();
        _send(_TouchDelta(center, center, scale, 0, centerLocked: true));
      }
    } else if (_state == GestureState.panning) {
      _singleMoved = true;
      _dirty = true;
      _scheduleFlush();
    }
  }

  void _scheduleFlush() {
    if (_frameScheduled) return;
    _frameScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frameScheduled = false;
      if (!_disposed) _flush();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _flush() {
    if (!_dirty || _pointers.isEmpty) {
      _dirty = false;
      return;
    }
    _dirty = false;
    final points = _pointers.values.take(2).toList(growable: false);
    final previousMidpoint = _midpoint;
    if (points.length == 1) {
      final position = points.first;
      if (previousMidpoint != null && previousMidpoint != position) {
        _send(_TouchDelta(previousMidpoint, position, 1, 0));
      }
      _midpoint = position;
      return;
    }
    final vector = points[1] - points[0];
    final midpoint = (points[0] + points[1]) / 2;
    final span = vector.distance;
    final angle = math.atan2(vector.dy, vector.dx);
    final previousSpan = _span;
    final previousAngle = _angle;
    if (previousMidpoint != null && previousSpan != null && previousAngle != null) {
      final size = viewportSize();
      final center = size == null ? midpoint : Offset(size.width / 2, size.height / 2);
      if (_handleVerticalSwipe(midpoint, span, angle, center)) {
        _midpoint = midpoint;
        _span = span;
        _angle = angle;
        return;
      }
      if (lockToScreenCenter) {
        if (previousSpan < config.minimumSpan && span >= config.minimumSpan) {
          _pending.clear();
          unawaited(_nativeCommand('beginCenterLockedGesture'));
          _initialSpan = span;
          _resetTilt(midpoint, angle);
          _totalRotation = 0;
          _rotationActivated = false;
          _rotationOffset = 0;
          _lastScale = 1;
          _lastRotation = 0;
        } else if (previousSpan >= config.minimumSpan && span >= config.minimumSpan && _initialSpan != null) {
          final difference = angle - previousAngle;
          final canRotate = previousSpan >= config.minimumSpan && span >= config.minimumSpan;
          if (canRotate) {
            _totalRotation += math.atan2(math.sin(difference), math.cos(difference));
          }
          final scale = pinchZoomEnabled ? span / _initialSpan! : 1.0;
          if (rotationEnabled && canRotate && !_rotationActivated) {
            final normalized = math.atan2(math.sin(_totalRotation), math.cos(_totalRotation));
            final arc = normalized.abs() * span / 2;
            final threshold = (span - _initialSpan!).abs() > config.strongPinchDistance
                ? config.rotationArcThresholdDuringPinch
                : config.rotationArcThreshold;
            if (arc >= threshold) {
              _rotationActivated = true;
              _rotationOffset = _totalRotation;
            }
          }
          final rotation = rotationEnabled && _rotationActivated ? _totalRotation - _rotationOffset : 0.0;
          if (scale != _lastScale || rotation != _lastRotation) {
            _send(_TouchDelta(center, center, scale, rotation, centerLocked: true));
            _lastScale = scale;
            _lastRotation = rotation;
          }
        }
      } else {
        final difference = angle - previousAngle;
        final turn = previousSpan >= config.minimumSpan && span >= config.minimumSpan
            ? math.atan2(math.sin(difference), math.cos(difference))
            : 0.0;
        final scale = pinchZoomEnabled && previousSpan >= config.minimumSpan && span >= config.minimumSpan
            ? span / previousSpan
            : 1.0;
        final rotation = rotationEnabled ? turn : 0.0;
        if (scale != 1.0 || rotation != 0.0) _send(_TouchDelta(midpoint, midpoint, scale, rotation));
      }
    }
    _midpoint = midpoint;
    _span = span;
    _angle = angle;
  }

  void _end(PointerEvent event) {
    if (!_pointers.containsKey(event.pointer)) return;
    _longPressTimer?.cancel();
    _flush();
    final previousState = _state;
    final beforeCount = _pointers.length;
    final travel = _verticalTravel;
    final completedTripSwipe = beforeCount == 2 &&
        event is PointerUpEvent &&
        travel != null &&
        travel.abs() >= config.tripSwipeDistance;
    if (beforeCount == 1 && _longPressOrigin != null) {
      if (event is PointerUpEvent) {
        onLongPressEnd?.call(event.localPosition);
      } else {
        onLongPressCancel?.call();
      }
      _longPressOrigin = null;
    }
    if (beforeCount == 1 && event is PointerUpEvent) {
      _velocityTracker?.addPosition(event.timeStamp, event.localPosition);
    }
    _pointers.remove(event.pointer);
    if (event is PointerUpEvent && _changedZoom &&
        (beforeCount == 2 || previousState == GestureState.quickZoom)) {
      _changedZoom = false;
      _snapPending = snapZoom;
      _finishZoom();
    }
    if (beforeCount >= 2) {
      _velocityTracker = null;
      _singleMoved = false;
      if (_pointers.length == 1) {
        _velocityTracker = VelocityTracker.withKind(event.kind)..addPosition(event.timeStamp, _pointers.values.first);
        _transition(GestureState.panning);
      } else if (_pointers.isEmpty) {
        _transition(GestureState.idle);
      }
    } else if (_pointers.isEmpty) {
      if (event is PointerUpEvent && previousState == GestureState.possibleTap) {
        _firstTap = event;
        _transition(GestureState.waitingSecondTap);
        _singleTapTimer?.cancel();
        _singleTapTimer = Timer(config.doubleTapTimeout, () {
          if (_disposed) return;
          _deliverFirstTap();
          _transition(GestureState.idle);
        });
      } else if (event is PointerUpEvent && previousState == GestureState.secondTapDown) {
        _transition(GestureState.idle);
        unawaited(_nativeCommand(_secondTapZoomOut ? 'animateMapZoomOut' : 'animateMapZoomIn'));
      } else if (event is PointerUpEvent && previousState == GestureState.panning && _singleMoved) {
        final velocity = _velocityTracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
        if (velocity.distance >= config.minFlingVelocity) {
          _flingVelocity = velocity.distance > config.maxFlingVelocity
              ? velocity / velocity.distance * config.maxFlingVelocity
              : velocity;
          _flingLastTick = null;
          _transition(GestureState.fling);
          _flingTicker.start();
        } else {
          _transition(GestureState.idle);
        }
      } else {
        _transition(GestureState.idle);
      }
      _velocityTracker = null;
      _singleMoved = false;
      _downPosition = null;
      _secondTapOrigin = null;
    }
    if (_pointers.length >= 2) {
      _pending.clear();
      unawaited(_nativeCommand('beginCenterLockedGesture'));
      _transition(GestureState.twoFingerTransform);
    }
    _rebase();
    if (completedTripSwipe) onTripComputerSwipe?.call(travel > 0);
  }

  @override
  void dispose() {
    _disposed = true;
    _longPressTimer?.cancel();
    _singleTapTimer?.cancel();
    _flingTicker.dispose();
    super.dispose();
  }
}

class _MapTouchTransformState extends State<MapTouchTransform> with SingleTickerProviderStateMixin {
  late final MapGestureController _controller;

  @override
  void initState() {
    super.initState();
    _controller = MapGestureController(
      vsync: this,
      viewportSize: () => context.size,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onLongPressMove: widget.onLongPressMove,
      onLongPressEnd: widget.onLongPressEnd,
      onLongPressCancel: widget.onLongPressCancel,
      onPanStart: widget.onPanStart,
      onTripComputerSwipe: widget.onTripComputerSwipe,
      panAfterLongPress: widget.panAfterLongPress,
      pinchZoomEnabled: widget.pinchZoomEnabled,
      rotationEnabled: widget.rotationEnabled,
      perspectiveEnabled: widget.perspectiveEnabled,
      snapZoom: widget.snapZoom,
      zoomOutOnSeparateTaps: widget.zoomOutOnSeparateTaps,
      lockToScreenCenter: widget.lockToScreenCenter,
      config: widget.config,
    );
  }

  @override
  void didUpdateWidget(covariant MapTouchTransform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.onTap = widget.onTap;
    _controller.onLongPress = widget.onLongPress;
    _controller.onLongPressMove = widget.onLongPressMove;
    _controller.onLongPressEnd = widget.onLongPressEnd;
    _controller.onLongPressCancel = widget.onLongPressCancel;
    _controller.onPanStart = widget.onPanStart;
    _controller.onTripComputerSwipe = widget.onTripComputerSwipe;
    _controller.panAfterLongPress = widget.panAfterLongPress;
    _controller.lockToScreenCenter = widget.lockToScreenCenter;
    _controller.updateTransformOptions(
      pinchZoom: widget.pinchZoomEnabled,
      rotation: widget.rotationEnabled,
      perspective: widget.perspectiveEnabled,
    );
    _controller.snapZoom = widget.snapZoom;
    _controller.zoomOutOnSeparateTaps = widget.zoomOutOnSeparateTaps;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _controller._down,
    onPointerMove: _controller._move,
    onPointerUp: _controller._end,
    onPointerCancel: _controller._end,
    child: widget.child,
  );
}
