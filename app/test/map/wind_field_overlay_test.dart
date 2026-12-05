import 'package:app/map/services/wind_field_service.dart';
import 'package:app/map/wind_field_overlay.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

WindField field({double speed = 6}) => WindField(
      west: 37,
      south: 55,
      east: 38,
      north: 56,
      columns: 2,
      rows: 2,
      vectors: List.generate(
        4,
        (_) => WindVector.fromMeteorological(speedMs: speed, fromDegrees: 0),
      ),
      fetchedAt: DateTime(2026, 1, 1),
    );

Widget host({
  required WindField field,
  required ValueListenable<CameraPosition?> camera,
  bool reducedMotion = false,
}) =>
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 400,
          child: WindFieldOverlay(
            field: field,
            camera: camera,
            color: Colors.black,
            reducedMotion: reducedMotion,
          ),
        ),
      ),
    );

void main() {
  // A newly sampled grid arrives after every camera idle, so the widget is
  // rebuilt with a different field object over and over. Disposing the ticker
  // and asking for another one used to trip Flutter's single-ticker check and
  // take the overlay down on the next pan.
  testWidgets('a new field keeps one ticker alive', (tester) async {
    final camera = ValueNotifier<CameraPosition?>(
      const CameraPosition(target: LatLng(55.5, 37.5), zoom: 10),
    );
    addTearDown(camera.dispose);

    await tester.pumpWidget(host(field: field(), camera: camera));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(host(field: field(speed: 9), camera: camera));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(host(field: field(speed: 12), camera: camera));
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('panning the camera does not rebuild the overlay', (tester) async {
    final camera = ValueNotifier<CameraPosition?>(
      const CameraPosition(target: LatLng(55.5, 37.5), zoom: 10),
    );
    addTearDown(camera.dispose);
    var builds = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 400,
            child: ValueListenableBuilder<WindField?>(
              valueListenable: ValueNotifier<WindField?>(field()),
              builder: (context, current, _) {
                builds++;
                return WindFieldOverlay(
                  field: current,
                  camera: camera,
                  color: Colors.black,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final afterFirstFrame = builds;

    for (var i = 0; i < 10; i++) {
      camera.value = CameraPosition(target: LatLng(55.5 + i * 0.01, 37.5), zoom: 10);
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(builds, afterFirstFrame);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion draws a still frame without a running ticker', (tester) async {
    final camera = ValueNotifier<CameraPosition?>(
      const CameraPosition(target: LatLng(55.5, 37.5), zoom: 10),
    );
    addTearDown(camera.dispose);

    await tester.pumpWidget(host(field: field(), camera: camera, reducedMotion: true));
    await tester.pump(const Duration(milliseconds: 50));
    camera.value = const CameraPosition(target: LatLng(55.6, 37.6), zoom: 10);
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });
}
