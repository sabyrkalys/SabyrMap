import 'package:app/map/circular_scale.dart';
import 'package:app/map/map_scale.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ring radius represents the stated distance at different zooms and latitudes', () {
    for (final zoom in [3.0, 8.0, 12.0, 18.0]) {
      for (final latitude in [0.0, 48.0, 75.0]) {
        final step = circularScaleStep(const Size(800, 400), zoom, latitude);
        expect(step.radius, greaterThan(0));
        expect(step.radius, lessThanOrEqualTo(80));
        expect(step.radius * metersPerDp(zoom, latitude), closeTo(step.meters, step.meters * 1e-9));
      }
    }
  });

  testWidgets('scale fills its map and does not intercept touches', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(onTap: () => taps++, behavior: HitTestBehavior.opaque),
              ),
              const Positioned.fill(
                child: CircularScale(zoom: 12, latitude: 48, bearing: 90, units: UnitSettings(), languageCode: 'ru'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(400, 300));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
