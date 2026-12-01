import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Hides both Android system bars app-wide: the status bar and the three
/// navigation buttons. A swipe from the screen edge shows them for a moment
/// over the app, and Android hides them again by itself (sticky immersive
/// mode). Flutter re-applies the mode when the app returns from the
/// background.
Future<void> configureSystemUi() {
  return SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
}

/// Shows the status bar without exposing Android navigation controls.
Future<void> setMapStatusBarVisible(bool visible) => visible
    ? SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: [SystemUiOverlay.top])
    : configureSystemUi();

/// Reapplies the current map UI policy when the app resumes.
class MapSystemUi extends StatefulWidget {
  const MapSystemUi({super.key, required this.showStatusBar, this.showOnLockScreen = false, this.keepScreenOn = false, required this.child});
  final bool showStatusBar;
  final bool showOnLockScreen;
  final bool keepScreenOn;
  final Widget child;

  @override
  State<MapSystemUi> createState() => _MapSystemUiState();
}

class _MapSystemUiState extends State<MapSystemUi> with WidgetsBindingObserver {
  static const _lockScreen = MethodChannel('sabyrmap/lock_screen');
  static const _screenAwake = MethodChannel('sabyrmap/screen_awake');

  Future<void> _applyScreenAwake() async {
    try {
      await _screenAwake.invokeMethod<void>('setKeepScreenOn', widget.keepScreenOn);
    } on MissingPluginException {
      // The Android activity owns this capability.
    } on PlatformException catch (error) {
      debugPrint('Cannot update screen-awake policy: $error');
    }
  }

  Future<void> _applyLockScreen() async {
    try {
      await _lockScreen.invokeMethod<void>('setShowWhenLocked', widget.showOnLockScreen);
    } on MissingPluginException {
      // The Android activity owns this capability; other platforms omit it.
    } on PlatformException catch (error) {
      debugPrint('Cannot update lock-screen visibility: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    setMapStatusBarVisible(widget.showStatusBar);
    _applyLockScreen();
    _applyScreenAwake();
  }

  @override
  void didUpdateWidget(MapSystemUi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showStatusBar != widget.showStatusBar) setMapStatusBarVisible(widget.showStatusBar);
    if (oldWidget.showOnLockScreen != widget.showOnLockScreen) _applyLockScreen();
    if (oldWidget.keepScreenOn != widget.keepScreenOn) _applyScreenAwake();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setMapStatusBarVisible(widget.showStatusBar);
      _applyLockScreen();
      _applyScreenAwake();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Fully transparent system navigation bar so the map shows beneath it;
/// its icons contrast the app theme. [systemNavigationBarContrastEnforced]
/// is off, otherwise Android adds its own scrim behind the gesture handle.
SystemUiOverlayStyle systemNavigationBarStyle(Brightness themeBrightness) {
  return SystemUiOverlayStyle(
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: themeBrightness == Brightness.light ? Brightness.dark : Brightness.light,
  );
}
