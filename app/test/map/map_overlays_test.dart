import 'dart:io';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/map/map_overlays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  testWidgets('zoom buttons: round, shadowed, + above −, each calls back', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MapZoomButtons(onZoomIn: () => calls.add('in'), onZoomOut: () => calls.add('out')),
          ),
        ),
      ),
    );

    final zoomIn = find.byKey(const Key('zoom_in_button'));
    final zoomOut = find.byKey(const Key('zoom_out_button'));
    expect(tester.getTopLeft(zoomIn).dy, lessThan(tester.getTopLeft(zoomOut).dy));
    for (final button in [zoomIn, zoomOut]) {
      final material = tester.widget<Material>(find.descendant(of: button, matching: find.byType(Material)).first);
      expect(material.shape, isA<CircleBorder>());
      expect(material.elevation, greaterThan(0));
      expect(material.color, Colors.white);
    }

    await tester.tap(zoomIn);
    await tester.tap(zoomOut);
    expect(calls, ['in', 'out']);
  });

  testWidgets('zoom grip changes zoom from the drag start and returns to its rest position', (tester) async {
    final zoom = ValueNotifier<double>(8.5);
    addTearDown(zoom.dispose);
    final ended = <double>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder(
            valueListenable: zoom,
            builder: (_, value, _) => MapZoomSlider(
              zoom: value,
              onMove: (level) => zoom.value = level,
              onEnd: ended.add,
            ),
          ),
        ),
      ),
    ));
    final grip = find.byKey(const Key('map_zoom_slider'));
    final thumb = find.descendant(of: grip, matching: find.byType(Material));
    final rest = tester.getCenter(thumb);
    expect(tester.getSize(thumb), const Size(34, 16));
    await tester.tap(grip);
    expect(zoom.value, 8.5);
    expect(ended, isEmpty);

    final drag = await tester.startGesture(rest);
    await drag.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(zoom.value, closeTo(10, 0.01));
    expect(tester.getCenter(thumb).dy, lessThan(rest.dy));
    await drag.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(zoom.value, closeTo(11, 0.01));
    await drag.up();
    await tester.pumpAndSettle();
    expect(ended, [11]);
    expect(tester.getCenter(thumb), rest);

    zoom.value = 21.75;
    await tester.pump();
    expect(tester.getCenter(thumb), rest);
    await tester.drag(grip, const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(zoom.value, 22);
    expect(tester.getCenter(thumb), rest);
  });

  testWidgets('target distance reacts to settings without replacing the target', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('distance_target_test_'));
    if (root == null) throw StateError('Could not create test directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final service = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(service.initialize);
    addTearDown(service.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListenableBuilder(
      listenable: service,
      builder: (_, __) => TargetDistanceLabel(
        from: const LatLng(0, 0),
        to: const LatLng(0, .01),
        units: service.value.units,
        color: Color(service.value.line.colorArgb),
      ),
    ))));
    expect(find.text('1,11 км'), findsOneWidget);
    await tester.runAsync(() => service.update((s) => s.copyWith(units: s.units.copyWith(distance: DistanceUnit.nautical))));
    await tester.pump();
    expect(find.text('0,60 NM'), findsOneWidget);
    await tester.runAsync(() => service.update((s) => s.copyWith(units: s.units.copyWith(distance: DistanceUnit.imperial))));
    await tester.pump();
    expect(find.text('0,69 mi'), findsOneWidget);
    await tester.runAsync(() => service.update((s) => s.copyWith(line: s.line.copyWith(color: '#0000FFFF'))));
    await tester.pump();
    final text = find.text('0,69 mi');
    final plate = tester.widget<DecoratedBox>(find.ancestor(of: text, matching: find.byType(DecoratedBox)));
    expect((plate.decoration as BoxDecoration).color, const Color(0x0000FFFF));
    expect(tester.widget<Text>(text).style!.shadows, isNotEmpty);
  });

  testWidgets('distance plate: the distance in white on the target colour', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: TargetDistanceLabel(from: LatLng(48, 37.8), to: LatLng(48.1, 37.8))),
        ),
      ),
    );

    final text = tester.widget<Text>(find.text('11,1 км'));
    expect(text.style!.color, Colors.white);
    final plate = tester.widget<DecoratedBox>(find.ancestor(of: find.byWidget(text), matching: find.byType(DecoratedBox)));
    expect((plate.decoration as BoxDecoration).color, Color(const TargetLineSettings().colorArgb));
  });
}
