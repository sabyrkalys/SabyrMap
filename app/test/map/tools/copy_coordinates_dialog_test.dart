import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/map/tools/copy_coordinates_dialog.dart';
import 'package:app/map/tools/copy_feedback.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/widgets/quick_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Roboto');
    for (final name in ['Regular', 'Medium', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$name.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  final copies = <String>[];
  setUp(() {
    copies.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      CopyFeedback.channel,
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copies.add((call.arguments as Map)['text'] as String);
        return null;
      },
    );
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      CopyFeedback.channel,
      null,
    ),
  );

  Future<void> open(WidgetTester tester, Size size, {double scale = 1, bool reducedMotion = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: AppTextScaler(TextScaler.linear(scale)), disableAnimations: reducedMotion),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCopyCoordinates(
                context,
                point: const LatLng(52.52, 13.405),
                zoom: 12,
                display: const DisplaySettings(
                  coordinateSystem: 'wgs84_dms',
                  additionalCoordinateSystem: 'pulkovo42_dms',
                ),
              ),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
  }

  Finder surface() => find.descendant(
    of: find.byType(Dialog),
    matching: find.byWidgetPredicate((w) => w is Material && w.color == Colors.white),
  );

  testWidgets('copies each complete field, keeps the window open, and copies edits only in that field', (tester) async {
    await open(tester, const Size(640, 1024));
    final controls = find.byType(TextField);
    expect(controls, findsNWidgets(8));
    for (final id in [
      'primary',
      'secondary',
      'latitude_longitude',
      'geo_uri',
      'preview',
      'geohash',
      'maidenhead',
      'olc',
    ]) {
      final value = tester.widget<TextField>(find.byKey(Key('copy_value_$id'))).controller!.text;
      final button = find.byKey(Key('copy_button_$id'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(copies.last, value);
      expect(find.byType(CopyCoordinatesDialog), findsOneWidget);
    }
    final field = find.byKey(const Key('copy_value_latitude_longitude'));
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Edited text');
    await tester.tap(find.byKey(const Key('copy_button_latitude_longitude')));
    await tester.pumpAndSettle();
    expect(copies.last, 'Edited text');
    expect(
      tester.widget<TextField>(find.byKey(const Key('copy_value_geo_uri'))).controller!.text,
      'geo:52.5200000,13.4050000',
    );
    await tester.tap(find.byKey(const Key('copy_coordinates_close')));
    await tester.pumpAndSettle();
    expect(find.byType(CopyCoordinatesDialog), findsNothing);
  });

  for (final size in [const Size(320, 570), const Size(640, 360), const Size(640, 1024), const Size(1024, 640)]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('centered relative dialog scrolls to the final field at $size and font $scale', (tester) async {
        await open(tester, size, scale: scale);
        final rect = tester.getRect(surface());
        expect(rect.width, closeTo(size.shortestSide * .85625, .1));
        expect(rect.center.dx, closeTo(size.width / 2, .1));
        expect(rect.center.dy, closeTo(size.height / 2, .1));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
        expect(rect.height, lessThanOrEqualTo(size.height * .9 + .1));
        // Flutter rounds text line metrics to logical pixels; native is 806.4 dp.
        if (size == const Size(640, 1024) && scale == 1) expect(rect.height, closeTo(806.4, 4));
        final last = find.byKey(const Key('copy_button_olc'));
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(copies.last, '9F4MGCC4+22');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('copy_coordinates_close')));
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('uses the global entrance duration and supports reduced motion', (tester) async {
    await open(tester, const Size(640, 1024));
    expect(
      ModalRoute.of(tester.element(find.byType(CopyCoordinatesDialog)))!.transitionDuration,
      QuickEntrance.duration,
    );
    await tester.tap(find.byKey(const Key('copy_coordinates_close')));
    await tester.pumpAndSettle();
    await open(tester, const Size(640, 1024), reducedMotion: true);
    expect(ModalRoute.of(tester.element(find.byType(CopyCoordinatesDialog)))!.transitionDuration, Duration.zero);
  });

  testWidgets('keyboard leaves the last field and close action accessible in landscape', (tester) async {
    await open(tester, const Size(640, 360));
    tester.view.viewInsets = const FakeViewPadding(bottom: 155);
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('copy_value_olc'));
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Edited OLC');
    await tester.ensureVisible(find.byKey(const Key('copy_button_olc')));
    await tester.tap(find.byKey(const Key('copy_button_olc')));
    await tester.pumpAndSettle();
    expect(copies.last, 'Edited OLC');
    await tester.tap(find.byKey(const Key('copy_coordinates_close')));
    await tester.pumpAndSettle();
    expect(find.byType(CopyCoordinatesDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('press and notice preserve dialog, scroll and focused edits at $size', (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        CopyFeedback.channel,
        (call) async => throw PlatformException(code: 'feedback_unavailable'),
      );
      await open(tester, size);
      final field = find.byKey(const Key('copy_value_olc'));
      final button = find.byKey(const Key('copy_button_olc'));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Edited value');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      final rect = tester.getRect(surface());
      final scroll = tester
          .state<ScrollableState>(find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first)
          .position;
      final offset = scroll.pixels;
      final editable = tester.widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText)));
      expect(editable.focusNode.hasFocus, isTrue);
      Material buttonMaterial() =>
          tester.widget<Material>(find.descendant(of: button, matching: find.byType(Material)).first);
      expect(buttonMaterial().elevation, 2);
      final press = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 100));
      expect(buttonMaterial().color, const Color(0xFFBFC1C1));
      expect(buttonMaterial().elevation, 6);
      expect(copies, isEmpty);
      await press.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(buttonMaterial().color, const Color(0xFFD6D8D8));
      expect(copies.single, 'Edited value');
      expect(find.text('Элемент скопирован.'), findsOneWidget);
      expect(tester.getRect(surface()), rect);
      expect(scroll.pixels, offset);
      expect(editable.focusNode.hasFocus, isTrue);
      expect(tester.getRect(find.byKey(const Key('copy_coordinates_notice'))).bottom, closeTo(size.height - 112, .1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.text('Элемент скопирован.'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Элемент скопирован.'), findsNothing);
      await tester.tap(find.byKey(const Key('copy_coordinates_close')));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('notice waits for clipboard success and reports a failed write', (tester) async {
    final pending = Completer<void>();
    final notices = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(CopyFeedback.channel, (call) async {
      notices.add(call.arguments as String);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') await pending.future;
      return null;
    });
    await open(tester, const Size(640, 1024));
    final button = find.byKey(const Key('copy_button_primary'));
    await tester.tap(button);
    await tester.pump();
    expect(notices, isEmpty);
    pending.complete();
    await tester.pumpAndSettle();
    expect(notices, ['Элемент скопирован.']);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') throw PlatformException(code: 'clipboard_failed');
      return null;
    });
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(notices.last, 'Не удалось скопировать в буфер обмена.');
    await tester.tap(find.byKey(const Key('copy_coordinates_close')));
    await tester.pumpAndSettle();
  });

  if (Platform.environment['COPY_COORDINATES_PREVIEW_DIR'] case final String directory) {
    for (final size in [const Size(640, 1024), const Size(1024, 640)]) {
      testWidgets('save private host preview at $size', (tester) async {
        final oldShadows = debugDisableShadows;
        debugDisableShadows = false;
        try {
          await open(tester, size);
          final boundary = tester.element(surface()).findAncestorRenderObjectOfType<RenderRepaintBoundary>()!;
          // Geometry accompanies the preview for comparison with the native dialog.
          File('$directory/copy-${size.width.toInt()}x${size.height.toInt()}-geometry.txt').writeAsStringSync(
            'surface: ${tester.getRect(surface())}\ntitle: ${tester.getRect(find.text('Координаты'))}\n'
            'first field: ${tester.getRect(find.byKey(const Key('copy_value_primary')))}\n'
            'first button: ${tester.getRect(find.byKey(const Key('copy_button_primary')))}\n',
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2.5);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            File(
              '$directory/copy-${size.width.toInt()}x${size.height.toInt()}.png',
            ).writeAsBytesSync(data!.buffer.asUint8List());
            image.dispose();
          });
        } finally {
          debugDisableShadows = oldShadows;
        }
      });
    }
  }
}
