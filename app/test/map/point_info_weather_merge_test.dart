import 'dart:async';

import 'package:app/map/point_info_sheet.dart';
import 'package:app/map/services/open_meteo_service.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  for (final size in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('weather follows the current point and ignores a late previous reading at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final point = ValueNotifier(const LatLng(52.52, 13.405));
      addTearDown(point.dispose);
      final first = Completer<WeatherInfo?>(), second = Completer<WeatherInfo?>();
      final requests = <LatLng>[];
      Future<WeatherInfo?> weather(double lat, double lng) {
        requests.add(LatLng(lat, lng));
        return requests.length == 1 ? first.future : second.future;
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ValueListenableBuilder<LatLng>(
              valueListenable: point,
              builder: (_, current, _) =>
                  PointInfoSheet(point: current, sk42: false, now: DateTime.utc(2026, 12, 5), fetchWeather: weather),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Загрузка…'), findsOneWidget);
      expect(requests, [const LatLng(52.52, 13.405)]);
      point.value = const LatLng(48.85, 2.35);
      await tester.pump();
      expect(requests.last, const LatLng(48.85, 2.35));
      first.complete(const WeatherInfo(temperatureC: -9));
      await tester.pump();
      expect(find.text('-9.0 °C'), findsNothing);
      second.complete(const WeatherInfo(temperatureC: 7));
      await tester.pumpAndSettle();
      expect(find.text('+7.0 °C'), findsOneWidget);
      expect(find.byKey(const Key('point_info_coordinates')), findsOneWidget);
      expect(find.byKey(const Key('point_info_close')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
