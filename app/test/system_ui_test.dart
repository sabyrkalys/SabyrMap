import 'package:app/system_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('configureSystemUi hides both system bars until a swipe from the edge (sticky immersive)', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await configureSystemUi();

    final modeCall = calls.singleWhere((c) => c.method == 'SystemChrome.setEnabledSystemUIMode');
    expect(modeCall.arguments, 'SystemUiMode.immersiveSticky');
  });

  testWidgets('status bar follows preference, temporary menus and app resume', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform, (call) async { if (call.method != 'SystemChrome.setSystemUIOverlayStyle') calls.add(call); return null; },
    );
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.method, 'SystemChrome.setEnabledSystemUIMode');
    expect(calls.last.arguments, 'SystemUiMode.immersiveSticky');
    calls.clear();
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: true, child: SizedBox())));
    expect(calls.last.method, 'SystemChrome.setEnabledSystemUIOverlays');
    expect(calls.last.arguments, ['SystemUiOverlay.top']);
    calls.clear();
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.arguments, 'SystemUiMode.immersiveSticky');
    calls.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls.last.arguments, 'SystemUiMode.immersiveSticky');
  });

  testWidgets('lock-screen policy follows settings and resumes', (tester) async {
    const channel = MethodChannel('sabyrmap/lock_screen');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async { calls.add(call); return null; });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.method, 'setShowWhenLocked');
    expect(calls.last.arguments, isFalse);
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, showOnLockScreen: true, child: SizedBox())));
    expect(calls.last.arguments, isTrue);
    calls.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls.last.arguments, isTrue);
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.arguments, isFalse);
  });

  testWidgets('screen-awake policy follows settings and resumes', (tester) async {
    const channel = MethodChannel('sabyrmap/screen_awake');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async { calls.add(call); return null; });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.method, 'setKeepScreenOn');
    expect(calls.last.arguments, isFalse);
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, keepScreenOn: true, child: SizedBox())));
    expect(calls.last.arguments, isTrue);
    calls.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(calls.last.arguments, isTrue);
    await tester.pumpWidget(const MaterialApp(home: MapSystemUi(showStatusBar: false, child: SizedBox())));
    expect(calls.last.arguments, isFalse);
  });

  test('navigation bar style is fully transparent with icons contrasting the theme', () {
    final light = systemNavigationBarStyle(Brightness.light);
    expect(light.systemNavigationBarColor, Colors.transparent);
    expect(light.systemNavigationBarDividerColor, Colors.transparent);
    expect(light.systemNavigationBarContrastEnforced, isFalse);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);

    expect(systemNavigationBarStyle(Brightness.dark).systemNavigationBarIconBrightness, Brightness.light);
  });
}
