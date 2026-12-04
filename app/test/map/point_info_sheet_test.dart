import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/map/point_info_data.dart';
import 'package:app/map/point_info_sheet.dart';
import 'package:app/map/services/open_meteo_service.dart';
import 'package:app/maps/dem/dem_manager.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Roboto');
    for (final name in ['Regular', 'Medium', 'Bold']) {
      final path = 'assets/fonts/Roboto-$name.ttf';
      font.addFont(rootBundle.load(path));
    }
    await font.load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  test('angle, offset and clock formatting preserve fractional zones and missing events', () {
    expect(formatAngleEw(8.14), '8.1° В');
    expect(formatAngleEw(-.62), '0.6° З');
    expect(formatAngleEw(-.04), '0.0°');
    expect(formatUtcOffset(const Duration(hours: 5, minutes: 45)), 'UTC+5:45');
    expect(formatUtcOffset(const Duration(hours: -3, minutes: -30)), 'UTC−3:30');
    expect(formatClock(null), '—');
    expect(formatInfoSunTime(DateTime.utc(2026, 12, 4, 8, 5)), '~08ч05');
    expect(formatInfoSunTime(null), '—');
  });

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    double scale = 1,
    bool knownTerrain = true,
    GlobalKey? boundary,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: AppTextScaler(TextScaler.linear(scale))),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: size.width > size.height ? Alignment.centerRight : Alignment.bottomCenter,
            child: SizedBox(
              width: size.width > size.height ? size.width / 2 : size.width,
              height: size.width > size.height ? size.height : null,
              child: RepaintBoundary(
                key: boundary,
                child: PointInfoSheet(
                  point: const LatLng(52.52, 13.405),
                  sk42: false,
                  additionalCoordinateSystem: 'sk42',
                  now: DateTime.utc(2026, 12, 4, 9),
                  deviceOffset: const Duration(hours: 3),
                  environment: PointInfoEnvironment(
                    declination: 4.4,
                    fieldStrength: 50123.8,
                    terrain: knownTerrain
                        ? const TerrainSample(elevationMeters: 99, slopePercent: 1)
                        : const TerrainSample(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('reference fields replace the old five-row sheet', (tester) async {
    await pump(tester, const Size(640, 1024));
    expect(find.text('Информация'), findsOneWidget);
    expect(find.byKey(const Key('point_info_additional_coordinates')), findsOneWidget);
    expect(find.text('+4.4°'), findsOneWidget);
    expect(find.text('50123\u202fnT'), findsOneWidget);
    expect(find.text('99\u202fм'), findsOneWidget);
    expect(find.text('1%'), findsOneWidget);
    expect(find.textContaining('Конвергенция'), findsNothing);
    expect(find.textContaining('UTC+3'), findsOneWidget);
    expect(find.textContaining('UTC+1'), findsOneWidget);
    expect(find.byKey(const Key('point_info_copy')), findsOneWidget);
    expect(find.byKey(const Key('point_info_close')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('point_info_panel'))).height, closeTo(196, .2));
  });

  testWidgets('unknown terrain remains unknown, without invented zeros', (tester) async {
    await pump(tester, const Size(640, 1024), knownTerrain: false);
    expect(tester.widget<Text>(find.byKey(const Key('point_info_elevation'))).data, '—');
    expect(tester.widget<Text>(find.byKey(const Key('point_info_slope'))).data, '—');
  });

  testWidgets('copy includes both coordinate formats, field, terrain and both time zones', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pump(tester, const Size(640, 1024));
    await tester.tap(find.byKey(const Key('point_info_copy')));
    expect(copied, contains('52.520000'));
    expect(copied, contains('X = '));
    expect(copied, contains('50123\u202fnT'));
    expect(copied, contains('↑99\u202fм'));
    expect(copied, contains('UTC+3'));
    expect(copied, contains('UTC+1'));
  });

  for (final size in [const Size(320, 570), const Size(640, 1024), const Size(640, 360), const Size(1024, 640)]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('readable panel and actions without overflow at $size and font $scale', (tester) async {
        final key = GlobalKey();
        await pump(tester, size, scale: scale, boundary: key);
        expect(tester.takeException(), isNull);
        final panel = tester.getRect(find.byKey(const Key('point_info_panel')));
        if (size.width > size.height) {
          expect(panel.left, size.width / 2);
          expect(panel.height, size.height);
        }
        expect(panel.right, size.width);
        expect(tester.getRect(find.byKey(const Key('point_info_copy'))).right, lessThanOrEqualTo(panel.right));
        final output = Platform.environment['POINT_INFO_PREVIEW_DIR'];
        if (output != null && scale == 1) {
          await tester.runAsync(() async {
            final render = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 2.5);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              '$output/panel-${size.width.toInt()}x${size.height.toInt()}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
  testWidgets('renders ПОГОДА section when fetchWeather returns data', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PointInfoSheet(
            point: const LatLng(55.75, 37.61),
            sk42: false,
            now: DateTime(2026, 9, 25, 12),
            fetchWeather: (_, _) async => const WeatherInfo(
              temperatureC: -6.3,
              apparentTemperatureC: -10.2,
              humidityPercent: 85,
              precipitationMm: 1.4,
              cloudCoverPercent: 90,
              pressureHpa: 1008.0,
              windSpeedMs: 5.0,
              windDirectionDeg: 45,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ПОГОДА'), findsOneWidget);
    expect(find.byKey(const Key('point_info_weather_temp')), findsOneWidget);
    expect(find.text('-6.3 °C (ощущ. -10.2 °C)'), findsOneWidget);
    expect(find.text('1.4 мм · 90%'), findsOneWidget);
    expect(find.text('5.0 м/с, СВ'), findsOneWidget);
    expect(find.text('756 мм рт. ст. · 85%'), findsOneWidget);
  });
}
