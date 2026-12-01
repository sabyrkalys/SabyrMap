import 'dart:async';

import 'package:app/map/map_touch_transform.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabyrmap/map');
  final calls = <Map<Object?, Object?>>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'transformMapGesture') calls.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('tracks midpoint and normalizes rotation at the angle boundary', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(150, 150), pointer: 11);
    final second = await tester.startGesture(const Offset(50, 151), pointer: 22);
    await second.moveTo(const Offset(50, 149));
    await tester.pump(const Duration(milliseconds: 20));
    expect(calls, isEmpty);
    await second.moveTo(const Offset(50, 140));
    await tester.pump();
    final value = calls.last;
    expect(value['fromX'] as double, closeTo(400, 0.001));
    expect(value['fromY'] as double, closeTo(300, 0.001));
    expect(value['toY'] as double, closeTo(300, 0.001));
    expect(value['centerLocked'], isTrue);
    expect((value['rotation'] as double).abs(), lessThan(0.1));
    expect(value['scale'] as double, closeTo(1.005, 0.001));
    await second.up();
    await first.up();
  });

  testWidgets('restarts the reference when pointer count changes', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 1);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 2);
    final third = await tester.startGesture(const Offset(300, 200), pointer: 3);
    await first.up();
    calls.clear();
    await third.moveTo(const Offset(302, 200));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(calls, hasLength(1));
    final value = calls.single;
    expect(value['fromX'] as double, closeTo(400, 0.001));
    expect(value['toX'] as double, closeTo(400, 0.001));
    expect(value['scale'] as double, closeTo(1, 0.02));
    expect((value['rotation'] as double).abs(), lessThan(0.02));
    await third.up();
    await second.up();
  });
  testWidgets('combines both pointer updates before applying a frame', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 31);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 32);
    await first.moveTo(const Offset(150, 50));
    await second.moveTo(const Offset(150, 150));
    await tester.pump();
    expect(calls, isEmpty);
    await second.moveTo(const Offset(130, 148));
    await tester.pump();
    expect(calls.single['scale'] as double, closeTo(1, 0.03));
    expect((calls.single['rotation'] as double).abs(), greaterThan(.1));
    await second.up();
    await first.up();
  });
  testWidgets('two-finger translation never sends a pan and pinch locks rotation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 91);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 92);
    for (final delta in [const Offset(40, 30), const Offset(100, 100)]) {
      await first.moveTo(const Offset(100, 100) + delta);
      await second.moveTo(const Offset(200, 100) + delta);
      await tester.pump();
      expect(calls, isEmpty);
    }
    await second.moveTo(const Offset(350, 200));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(calls.single['scale'] as double, closeTo(1.5, .001));
    expect(calls.single['fromX'], calls.single['toX']);
    expect(calls.single['fromY'], calls.single['toY']);
    calls.clear();
    await second.moveTo(const Offset(200, 350));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(calls.every((value) => value['rotation'] == 0.0), isTrue);
    await second.up();
    await first.up();
  });

  testWidgets('starts transforming on the first moved pointer without a recognition delay', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 101);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 102);
    await first.moveTo(const Offset(140, 130));
    await tester.pump(const Duration(milliseconds: 8));
    expect(calls, hasLength(1));
    expect(calls.single['centerLocked'], isTrue);
    expect(calls.single['fromX'], 400.0);
    expect(calls.single['toX'], 400.0);
    await second.moveTo(const Offset(240, 130));
    await tester.pump();
    expect(calls, hasLength(2));
    await first.up();
    await second.up();
  });

  testWidgets('one stationary finger still allows a responsive pinch', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 111);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 112);
    await second.moveTo(const Offset(250, 100));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(calls, hasLength(1));
    expect(calls.single['scale'] as double, closeTo(1.5, .001));
    expect(calls.single['fromX'], calls.single['toX']);
    await first.up();
    await second.up();
  });

  testWidgets('pans with one finger and rebases after a second finger lifts', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 41);
    await first.moveTo(const Offset(120, 110));
    await tester.pump();
    expect(calls.last['fromX'], 100.0);
    expect(calls.last['toX'], 120.0);
    expect(calls.last['scale'], 1.0);
    expect(calls.last['rotation'], 0.0);
    final second = await tester.startGesture(const Offset(220, 110), pointer: 42);
    await second.up();
    calls.clear();
    await first.moveTo(const Offset(125, 110));
    await tester.pump();
    expect(calls.single['fromX'], 120.0);
    expect(calls.single['toX'], 125.0);
    await first.up();
  });

  testWidgets('bounds the platform queue while preserving pending movement', (tester) async {
    final gate = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'transformMapGesture') {
        calls.add(call.arguments as Map<Object?, Object?>);
        if (calls.length == 1) await gate.future;
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final pointer = await tester.startGesture(const Offset(100, 100), pointer: 51);
    await pointer.moveTo(const Offset(110, 100));
    await tester.pump();
    await pointer.moveTo(const Offset(120, 100));
    await tester.pump();
    await pointer.moveTo(const Offset(130, 100));
    await tester.pump();
    expect(calls, hasLength(1));
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(calls, hasLength(2));
    expect(calls.last['fromX'], 110.0);
    expect(calls.last['toX'], 130.0);
    await pointer.up();
  });
  testWidgets('optionally uses the screen center for a two-finger transform', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MapTouchTransform(lockToScreenCenter: true, child: SizedBox.expand())),
    );
    final first = await tester.startGesture(const Offset(100, 100), pointer: 61);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 62);
    await second.moveTo(const Offset(250, 120));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    final size = tester.getSize(find.byType(MapTouchTransform));
    expect(calls.single['fromX'], size.width / 2);
    expect(calls.single['fromY'], size.height / 2);
    expect(calls.single['toX'], size.width / 2);
    expect(calls.single['toY'], size.height / 2);
    await second.up();
    await first.up();
  });
  testWidgets('queued rotation and scale are combined after unlocking', (tester) async {
    final gate = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'transformMapGesture') {
        calls.add(call.arguments as Map<Object?, Object?>);
        if (calls.length == 1) await gate.future;
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 71);
    await first.moveTo(const Offset(110, 100));
    await tester.pump();
    final second = await tester.startGesture(const Offset(210, 100), pointer: 72);
    await second.moveTo(const Offset(110, 200));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    await second.moveTo(const Offset(110, 250));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(calls, hasLength(1));
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(calls, hasLength(2));
    final combined = calls.last;
    expect(combined['fromX'] as double, closeTo(400, .001));
    expect(combined['fromY'] as double, closeTo(300, .001));
    expect(combined['toX'] as double, closeTo(400, .001));
    expect(combined['toY'] as double, closeTo(300, .001));
    expect(combined['scale'] as double, closeTo(1.5, .001));
    expect(combined['rotation'] as double, closeTo(0, .001));
    await second.up();
    await first.up();
  });
  testWidgets('zoom and angle are measured from the start and can return to their base values', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 301);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 302);
    await second.moveTo(const Offset(300, 100));
    await tester.pump();
    expect(calls.last['scale'], closeTo(2, .0001));
    await second.moveTo(const Offset(250, 100));
    await tester.pump();
    expect(calls.last['scale'], closeTo(1.5, .0001));
    await second.moveTo(const Offset(200, 100));
    await tester.pump();
    expect(calls.last['scale'], closeTo(1, .0001));
    expect(calls.last['rotation'], closeTo(0, .0001));
    expect(calls.last['centerLocked'], isTrue);
    await second.up();
    await first.up();
  });

  testWidgets('pinch remains responsive without rotating at very short span', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 601);
    final second = await tester.startGesture(const Offset(112, 100), pointer: 602);
    await second.moveTo(const Offset(120, 106));
    await tester.pump();
    expect(calls.last['scale'] as double, greaterThan(1.6));
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(140, 112));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.up();
    await first.up();
  });

  testWidgets('small span unlocks without angular jump and continues rotation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 603);
    final second = await tester.startGesture(const Offset(120, 100), pointer: 604);
    await second.moveTo(const Offset(110, 120));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(120, 140));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(95, 150));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.1));
    await second.up();
    await first.up();
  });

  testWidgets('fingers separated by 50 pixels rotate without a large activation threshold', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 305);
    final second = await tester.startGesture(const Offset(150, 100), pointer: 306);
    await second.moveTo(const Offset(100, 150));
    await tester.pump();
    expect(calls, isEmpty);
    await second.moveTo(const Offset(90, 149));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.1));
    expect(calls.last['centerLocked'], isTrue);
    await second.up();
    await first.up();
  });

  testWidgets('rotation wins over a small simultaneous span change at gesture start', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 703);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 704);
    await second.moveTo(const Offset(195, 115));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(190, 130));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(180, 150));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.1));
    expect(calls.last['scale'] as double, greaterThan(.9));
    await second.up();
    await first.up();
  });

  testWidgets('pinch unlocks rotation smoothly when arc threshold is crossed', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 811);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 812);
    await second.moveTo(const Offset(260, 100));
    await tester.pump();
    expect(calls.last['scale'], closeTo(1.6, .001));
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(240, 180));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(220, 210));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.1));
    expect(calls.last['scale'] as double, greaterThan(1.6));
    expect(calls.last['centerLocked'], isTrue);
    expect(calls.last['fromX'], calls.last['toX']);
    await second.up();
    await first.up();
  });

  testWidgets('strong pinch uses the 22 dp arc threshold before unlocking', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 813);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 814);
    await second.moveTo(const Offset(260, 100));
    await tester.pump();
    await second.moveTo(const Offset(254.55, 141.41));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(253.01, 146.78));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(248.35, 159.94));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.05));
    expect(calls.last['scale'], closeTo(1.6, .01));
    await second.up();
    await first.up();
  });

  testWidgets('strong pinch unlocks without an immediate angle jump', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 701);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 702);
    await second.moveTo(const Offset(240, 104));
    await tester.pump();
    await second.moveTo(const Offset(280, 145));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    expect(calls.last['scale'] as double, greaterThan(1.8));
    await second.up();
    await first.up();
  });

  testWidgets('pinch zoom unlocks rotation after sufficient angular movement', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 307);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 308);

    await second.moveTo(const Offset(240, 104));
    await tester.pump();
    expect(calls.last['scale'] as double, greaterThan(1.39));
    expect(calls.last['rotation'], 0.0);

    await second.moveTo(const Offset(280, 110));
    await tester.pump();
    expect(calls.last['scale'] as double, greaterThan(1.8));
    expect(calls.last['rotation'], 0.0);

    await second.moveTo(const Offset(280, 145));
    await tester.pump();
    expect(calls.last['rotation'], 0.0);
    await second.moveTo(const Offset(270, 165));
    await tester.pump();
    expect((calls.last['rotation'] as double).abs(), greaterThan(.05));
    await second.up();
    await first.up();
  });

  testWidgets('disabled rotation keeps pinch zoom while suppressing bearing changes', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MapTouchTransform(rotationEnabled: false, child: SizedBox.expand())),
    );
    final first = await tester.startGesture(const Offset(100, 100), pointer: 311);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 312);
    await second.moveTo(const Offset(100, 250));
    await tester.pump();
    expect(calls.last['scale'], closeTo(1.5, .0001));
    expect(calls.last['rotation'], 0.0);
    expect(calls.last['centerLocked'], isTrue);
    await second.up();
    await first.up();
  });

  for (final centered in [true, false]) {
    testWidgets('disabled pinch preserves map rotation and double tap (centered: $centered)', (tester) async {
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        if (call.method == 'transformMapGesture') calls.add(call.arguments as Map<Object?, Object?>);
        return null;
      });
      await tester.pumpWidget(MaterialApp(
        home: MapTouchTransform(
          lockToScreenCenter: centered,
          pinchZoomEnabled: false,
          snapZoom: true,
          child: const SizedBox.expand(),
        ),
      ));
      final first = await tester.startGesture(const Offset(200, 200));
      final second = await tester.startGesture(const Offset(300, 200));
      await second.moveTo(const Offset(400, 200));
      await tester.pump();
      expect(calls, isEmpty);
      await second.moveTo(const Offset(200, 400));
      await tester.pump();
      await second.moveTo(const Offset(150, 400));
      await tester.pump();
      expect(calls.last['scale'], 1.0);
      expect((calls.last['rotation'] as double).abs(), greaterThan(.05));
      await second.up();
      await first.up();
      expect(methods, isNot(contains('snapMapZoom')));

      await tester.tapAt(const Offset(250, 250));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(const Offset(250, 250));
      expect(methods, contains('animateMapZoomIn'));
    });
  }

  for (final enabled in [true, false]) {
    testWidgets('vertical two-finger movement tilts only when enabled ($enabled)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MapTouchTransform(perspectiveEnabled: enabled, child: const SizedBox.expand()),
      ));
      final first = await tester.startGesture(const Offset(180, 180));
      final second = await tester.startGesture(const Offset(300, 180));
      await first.moveBy(const Offset(0, 50));
      await second.moveBy(const Offset(0, 50));
      await tester.pump();
      if (enabled) {
        expect(calls.single['tiltDelta'], closeTo(14.4, .01));
        expect(calls.single['scale'], 1.0);
        expect(calls.single['rotation'], 0.0);
        expect(calls.single['centerLocked'], isTrue);
      } else {
        expect(calls, isEmpty);
      }
      await first.moveBy(const Offset(0, -100));
      await second.moveBy(const Offset(0, -100));
      await tester.pump();
      if (enabled) {
        expect(calls.last['tiltDelta'], closeTo(-14.4, .01));
      } else {
        expect(calls, isEmpty);
      }
      await second.up();
      await first.up();
    });
  }

  testWidgets('trip swipe opens and closes on release with perspective off', (tester) async {
    final requests = <bool>[];
    await tester.pumpWidget(MaterialApp(
      home: MapTouchTransform(onTripComputerSwipe: requests.add, child: const SizedBox.expand()),
    ));
    for (final dy in [20.0, 90.0, -90.0]) {
      final first = await tester.startGesture(const Offset(180, 240));
      final second = await tester.startGesture(const Offset(300, 240));
      await first.moveBy(Offset(0, dy));
      await second.moveBy(Offset(0, dy));
      await tester.pump();
      expect(requests, dy < 0 ? [true] : isEmpty);
      await second.up();
      await first.up();
      await tester.pump();
    }
    expect(requests, [true, false]);
    expect(calls, isEmpty);
  });

  testWidgets('pinch with vertical drift stays a zoom gesture', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MapTouchTransform(perspectiveEnabled: true, child: SizedBox.expand()),
    ));
    final first = await tester.startGesture(const Offset(180, 180));
    final second = await tester.startGesture(const Offset(300, 180));
    await first.moveBy(const Offset(-30, 45));
    await second.moveBy(const Offset(30, 45));
    await tester.pump();
    expect(calls.single['scale'], closeTo(1.5, .001));
    expect(calls.single.containsKey('tiltDelta'), isFalse);
    await first.moveBy(const Offset(30, 30));
    await second.moveBy(const Offset(-30, 30));
    await tester.pump();
    expect(calls.last.containsKey('tiltDelta'), isFalse);
    await second.up();
    await first.up();
  });

  testWidgets('a queued two-finger update is sent before a resumed single-finger pan', (tester) async {
    final gate = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'transformMapGesture') {
        calls.add(call.arguments as Map<Object?, Object?>);
        if (calls.length == 1) await gate.future;
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 321);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 322);
    await second.moveTo(const Offset(240, 100));
    await tester.pump();
    await second.moveTo(const Offset(260, 100));
    await tester.pump();
    await second.up();
    await first.moveTo(const Offset(110, 100));
    await tester.pump();
    gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(calls.length, 3);
    expect(calls[1]['centerLocked'], isTrue);
    expect(calls[1]['scale'], closeTo(1.6, .0001));
    expect(calls[2]['centerLocked'], isFalse);
    expect(calls[2]['fromX'], 100.0);
    expect(calls[2]['toX'], 110.0);
    await first.up();
  });

  testWidgets('queued pan cannot shift the center after the second finger lands', (tester) async {
    final gate = Completer<void>();
    final methods = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'transformMapGesture') {
        calls.add(call.arguments as Map<Object?, Object?>);
        if (calls.length == 1) await gate.future;
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 331);
    await first.moveTo(const Offset(120, 100));
    await tester.pump();
    await first.moveTo(const Offset(140, 100));
    await tester.pump();
    final second = await tester.startGesture(const Offset(240, 100), pointer: 332);
    await second.moveTo(const Offset(290, 100));
    await tester.pump();
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(calls, hasLength(2));
    expect(calls.last['centerLocked'], isTrue);
    expect(calls.last['scale'], closeTo(1.5, .0001));
    expect(methods.indexOf('beginCenterLockedGesture'), lessThan(methods.lastIndexOf('transformMapGesture')));
    await second.up();
    await first.up();
  });

  testWidgets('single-finger fling decays and a new touch stops it immediately', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final finger = await tester.startGesture(const Offset(100, 100), pointer: 201);
    await finger.moveTo(const Offset(120, 100), timeStamp: const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    await finger.moveTo(const Offset(160, 100), timeStamp: const Duration(milliseconds: 40));
    await tester.pump(const Duration(milliseconds: 20));
    await finger.moveTo(const Offset(200, 100), timeStamp: const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 20));
    await finger.up(timeStamp: const Duration(milliseconds: 65));
    await tester.pump(const Duration(milliseconds: 16));
    final before = calls.length;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
    expect(calls.length, greaterThan(before));
    final next = await tester.startGesture(const Offset(300, 200), pointer: 202);
    await tester.pump();
    final afterDown = calls.length;
    await tester.pump(const Duration(milliseconds: 200));
    expect(calls.length, afterDown);
    await next.up();
  });

  testWidgets('releasing a two-finger gesture never starts a pan fling', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 211);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 212);
    await second.moveTo(const Offset(250, 130), timeStamp: const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 16));
    await second.up(timeStamp: const Duration(milliseconds: 25));
    await first.up(timeStamp: const Duration(milliseconds: 30));
    await tester.pump();
    final stopped = calls.length;
    await tester.pump(const Duration(milliseconds: 200));
    expect(calls.length, stopped);
  });

  testWidgets('single tap waits for the double-tap window', (tester) async {
    final taps = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(onTap: (event) => taps.add(event.localPosition), child: const SizedBox.expand()),
      ),
    );
    await tester.tapAt(const Offset(120, 140));
    await tester.pump(const Duration(milliseconds: 259));
    expect(taps, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(taps, [const Offset(120, 140)]);
  });

  testWidgets('double tap zooms once and does not deliver a single tap', (tester) async {
    final methods = <String>[];
    final taps = <Offset>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(onTap: (event) => taps.add(event.localPosition), child: const SizedBox.expand()),
      ),
    );
    await tester.tapAt(const Offset(120, 140));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(125, 140));
    await tester.pump(const Duration(milliseconds: 300));
    expect(methods.where((name) => name == 'animateMapZoomIn'), hasLength(1));
    expect(taps, isEmpty);
  });

  testWidgets('double-tap drag zooms around center and does not animate an extra zoom', (tester) async {
    final methods = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'transformMapGesture') calls.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(child: SizedBox.expand())));
    await tester.tapAt(const Offset(120, 140));
    await tester.pump(const Duration(milliseconds: 100));
    final finger = await tester.startGesture(const Offset(120, 140));
    await finger.moveTo(const Offset(120, 180));
    await tester.pump();
    expect(calls, hasLength(1));
    expect(calls.single['centerLocked'], isTrue);
    expect(calls.single['fromX'], 400.0);
    expect(calls.single['fromY'], 300.0);
    expect(calls.single['scale'] as double, closeTo(1.5157165665, .00001));
    await finger.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(methods, isNot(contains('animateMapZoomIn')));
  });

  testWidgets('long press fires once, and movement or another finger cancels it', (tester) async {
    final positions = <Offset>[];
    final taps = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(
          onLongPress: positions.add,
          onTap: (event) => taps.add(event.localPosition),
          child: const SizedBox.expand(),
        ),
      ),
    );
    final hold = await tester.startGesture(const Offset(120, 140), pointer: 401);
    await tester.pump(const Duration(milliseconds: 450));
    expect(positions, [const Offset(120, 140)]);
    await hold.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, isEmpty);

    final moving = await tester.startGesture(const Offset(100, 100), pointer: 402);
    await moving.moveTo(const Offset(120, 100));
    await tester.pump(const Duration(milliseconds: 500));
    await moving.up();
    await tester.pump();
    final first = await tester.startGesture(const Offset(100, 100), pointer: 403);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 404);
    await tester.pump(const Duration(milliseconds: 500));
    expect(positions, hasLength(1));
    await second.up();
    await first.up();
  });

  testWidgets('stationary long press finishes on release and ordinary drag reports pan', (tester) async {
    final ends = <Offset>[];
    var pans = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(onLongPressEnd: ends.add, onPanStart: () => pans++, child: const SizedBox.expand()),
      ),
    );
    final hold = await tester.startGesture(const Offset(100, 100), pointer: 505);
    await tester.pump(const Duration(milliseconds: 450));
    expect(ends, isEmpty);
    await hold.up();
    expect(ends, [const Offset(100, 100)]);
    final drag = await tester.startGesture(const Offset(200, 200), pointer: 506);
    await drag.moveTo(const Offset(230, 200));
    await tester.pump();
    expect(pans, 1);
    await drag.up();
  });

  testWidgets('hold then drag pans and reports release', (tester) async {
    final ends = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(panAfterLongPress: true, onLongPressEnd: ends.add, child: const SizedBox.expand()),
      ),
    );
    final finger = await tester.startGesture(const Offset(100, 100), pointer: 510);
    await tester.pump(const Duration(milliseconds: 450));
    await finger.moveTo(const Offset(135, 110));
    await tester.pump();
    expect(calls, isNotEmpty);
    expect(calls.last['fromX'], 100.0);
    expect(calls.last['toX'], 135.0);
    await finger.up();
    expect(ends, [const Offset(135, 110)]);
  });

  testWidgets('adding a second finger cancels held pan once', (tester) async {
    var cancellations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(
          panAfterLongPress: true,
          onLongPressCancel: () => cancellations++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final first = await tester.startGesture(const Offset(100, 100), pointer: 511);
    await tester.pump(const Duration(milliseconds: 450));
    await first.moveTo(const Offset(130, 100));
    await tester.pump();
    final second = await tester.startGesture(const Offset(200, 100), pointer: 512);
    expect(cancellations, 1);
    await second.up();
    await first.up();
    expect(cancellations, 1);
  });

  testWidgets('long press measures after movement and finishes at the release point', (tester) async {
    final starts = <Offset>[];
    final moves = <Offset>[];
    final ends = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(
          onLongPress: starts.add,
          onLongPressMove: moves.add,
          onLongPressEnd: ends.add,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(100, 100), pointer: 501);
    await tester.pump(const Duration(milliseconds: 450));
    expect(starts, [const Offset(100, 100)]);
    expect(ends, isEmpty);
    await gesture.moveTo(const Offset(104, 100));
    expect(moves, isEmpty);
    await gesture.moveTo(const Offset(120, 110));
    expect(moves, [const Offset(120, 110)]);
    await gesture.up();
    expect(ends, [const Offset(120, 110)]);
  });

  testWidgets('long press cancellation and a second finger cancel measurement', (tester) async {
    var canceled = 0;
    final ends = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(
          onLongPressCancel: () => canceled++,
          onLongPressEnd: ends.add,
          child: const SizedBox.expand(),
        ),
      ),
    );
    final first = await tester.startGesture(const Offset(100, 100), pointer: 502);
    await tester.pump(const Duration(milliseconds: 450));
    final second = await tester.startGesture(const Offset(200, 100), pointer: 503);
    expect(canceled, 1);
    await second.up();
    await first.up();
    expect(ends, isEmpty);
  });

  testWidgets('separate taps zoom out when map zoom-out is enabled', (tester) async {
    final methods = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return null;
    });
    final taps = <Offset>[];
    await tester.pumpWidget(MaterialApp(home: MapTouchTransform(
      zoomOutOnSeparateTaps: true,
      onTap: (event) => taps.add(event.localPosition),
      child: const SizedBox.expand(),
    )));
    await tester.tapAt(const Offset(130, 150));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(280, 150));
    await tester.pump(const Duration(milliseconds: 300));
    expect(methods.where((method) => method == 'animateMapZoomOut'), hasLength(1));
    expect(taps, isEmpty);
  });

  testWidgets('snap waits for pinch transforms and happens once when the pinch ends', (tester) async {
    final methods = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: MapTouchTransform(snapZoom: true, child: SizedBox.expand())));
    final first = await tester.startGesture(const Offset(100, 100), pointer: 301);
    final second = await tester.startGesture(const Offset(200, 100), pointer: 302);
    await second.moveTo(const Offset(248, 100));
    await tester.pump();
    expect(methods, contains('transformMapGesture'));
    expect(methods, isNot(contains('snapMapZoom')));
    await second.up();
    await first.up();
    await tester.pump();
    expect(methods.last, 'snapMapZoom');
    expect(methods.where((method) => method == 'snapMapZoom'), hasLength(1));
  });

  testWidgets('a distant second tap dispatches two single taps rather than a double', (tester) async {
    final taps = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(onTap: (event) => taps.add(event.localPosition), child: const SizedBox.expand()),
      ),
    );
    await tester.tapAt(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(const Offset(200, 100));
    await tester.pump(const Duration(milliseconds: 260));
    expect(taps, [const Offset(100, 100), const Offset(200, 100)]);
  });

  testWidgets('reports a short single-pointer tap but not a drag, cancellation or multi-touch', (tester) async {
    final taps = <Offset>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MapTouchTransform(onTap: (event) => taps.add(event.localPosition), child: const SizedBox.expand()),
      ),
    );
    await tester.tapAt(const Offset(120, 140));
    await tester.pump(const Duration(milliseconds: 261));
    expect(taps, [const Offset(120, 140)]);

    final drag = await tester.startGesture(const Offset(100, 100), pointer: 81);
    await drag.moveTo(const Offset(150, 100));
    await drag.up();
    final canceled = await tester.startGesture(const Offset(110, 110), pointer: 82);
    await canceled.cancel();
    final first = await tester.startGesture(const Offset(140, 140), pointer: 83);
    final second = await tester.startGesture(const Offset(220, 140), pointer: 84);
    await second.up();
    await first.up();
    await tester.pump();
    expect(taps, [const Offset(120, 140)]);
  });
}
