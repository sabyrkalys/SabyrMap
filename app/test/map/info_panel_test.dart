import 'package:app/map/info_panel.dart';
import 'package:app/menu/menu_toggles.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  const center = LatLng(47.99580, 37.81465);
  Map<MenuToggle, bool> toggles([Map<MenuToggle, bool> overrides = const {}]) => {
    for (final t in MenuToggle.values) t: t.defaultValue,
    MenuToggle.settingsCenterCoordinates: true,
    MenuToggle.mapsMapScale: true,
    MenuToggle.mapsScaleBar: true,
    ...overrides,
  };

  Future<void> pump(
    WidgetTester tester, {
    Map<MenuToggle, bool>? t,
    LatLng? target,
    bool recording = false,
    double zoom = 6.2,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: InfoPanel(center: center, zoom: zoom, target: target, recording: recording, toggles: t ?? toggles()),
          ),
        ),
      ),
    );
  }

  testWidgets('status style changes panel background and text without rescaling the distance bar', (tester) async {
    await pump(tester);
    final scaleBar = find.byKey(const Key('info_scale_bar'));
    final paintedBar = find.descendant(of: scaleBar, matching: find.byType(Container));
    final barWidth = tester.getSize(paintedBar).width;
    const background = Color(0xDF000000);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Align(
      alignment: Alignment.topLeft,
      child: InfoPanel(
        center: center,
        zoom: 6.2,
        recording: false,
        toggles: toggles(),
        size: StatusPanelSize.veryLarge,
        background: background,
      ),
    ))));
    final panel = tester.widget<Container>(find.byKey(const Key('info_panel')));
    expect((panel.decoration as BoxDecoration).color, background);
    final coordinates = tester.widget<Text>(find.byKey(const Key('info_line_coordinates')));
    expect(coordinates.style!.fontSize, 17.5);
    expect(coordinates.style!.color, Colors.white);
    expect(tester.getSize(paintedBar).width, barWidth);
  });

  testWidgets('target bearing updates for the selected north reference', (tester) async {
    Future<String> show(NorthReference reference) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: InfoPanel(
        center: center, zoom: 6, target: const LatLng(48.5, 38.0), recording: false,
        toggles: toggles(), units: UnitSettings(northReference: reference), coordinateSystem: 'sk42',
      ))));
      final texts = tester.widgetList<Text>(find.descendant(of: find.byKey(const Key('info_line_target')), matching: find.byType(Text)));
      return texts.single.data!;
    }
    final trueNorth = await show(NorthReference.trueNorth);
    final gridNorth = await show(NorthReference.gridNorth);
    final magneticNorth = await show(NorthReference.magneticNorth);
    expect(gridNorth, isNot(trueNorth));
    expect(magneticNorth, isNot(trueNorth));
  });

  testWidgets('line 1: WGS84 degrees by default, СК-42 X/Y with the toggle', (tester) async {
    await pump(tester);
    expect(find.text('47.995800° N 37.814650° E'), findsOneWidget);

    await pump(tester, t: toggles({MenuToggle.settingsSk42Grid: true}));
    expect(find.text('X = 5318741  Y = 7411649'), findsOneWidget);
  });

  testWidgets('main and additional coordinates use independent selected formats', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfoPanel(
            center: center,
            zoom: 6,
            recording: false,
            toggles: toggles(),
            coordinateSystem: 'geo_uri',
            additionalCoordinateSystem: 'wgs84_dm',
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.byKey(const Key('info_line_coordinates'))).data, 'geo:47.9958000,37.8146500');
    expect(
      tester.widget<Text>(find.byKey(const Key('info_line_additional_coordinates'))).data,
      '47°59.748′ N 37°48.879′ E',
    );
  });

  testWidgets('line 1 follows «Координаты центра экрана»', (tester) async {
    await pump(tester, t: toggles({MenuToggle.settingsCenterCoordinates: false}));
    expect(find.byKey(const Key('info_line_coordinates')), findsNothing);
  });

  testWidgets('additional coordinates appear below the main coordinates', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfoPanel(
            center: center,
            zoom: 6,
            recording: false,
            toggles: toggles(),
            additionalCoordinateSystem: 'sk42',
          ),
        ),
      ),
    );
    expect(find.text('47.995800° N 37.814650° E'), findsOneWidget);
    final extra = find.byKey(const Key('info_line_additional_coordinates'));
    expect(tester.widget<Text>(extra).data, 'X = 5318741  Y = 7411649');
    expect(
      tester.getTopLeft(extra).dy,
      greaterThan(tester.getTopLeft(find.byKey(const Key('info_line_coordinates'))).dy),
    );
    expect(tester.widget<Text>(extra).style!.color, const Color(0xFF1976D2));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InfoPanel(
            center: center,
            zoom: 6,
            recording: false,
            toggles: toggles({MenuToggle.settingsCenterCoordinates: false}),
            additionalCoordinateSystem: 'sk42',
            additionalCoordinatesVisible: false,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('info_line_coordinates')), findsNothing);
    expect(find.byKey(const Key('info_line_additional_coordinates')), findsNothing);
  });

  testWidgets('line 2: scale and zoom follow «Масштаб карты», bar follows «Масштабная линейка»', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('info_scale_text')), findsOneWidget);
    expect(find.text('6/22'), findsOneWidget);
    expect(find.byKey(const Key('info_scale_bar')), findsOneWidget);

    await pump(tester, t: toggles({MenuToggle.mapsMapScale: false}));
    expect(find.byKey(const Key('info_scale_text')), findsNothing);
    expect(find.byKey(const Key('info_zoom_text')), findsNothing);
    expect(find.byKey(const Key('info_scale_bar')), findsOneWidget);

    await pump(tester, t: toggles({MenuToggle.mapsScaleBar: false}));
    expect(find.byKey(const Key('info_scale_bar')), findsNothing);
  });

  testWidgets('track icon only while recording and «Статус записи трека» is on', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('info_track_icon')), findsNothing);
    await pump(tester, recording: true);
    expect(find.byKey(const Key('info_track_icon')), findsOneWidget);
    await pump(tester, recording: true, t: toggles({MenuToggle.positioningRecordingStatus: false}));
    expect(find.byKey(const Key('info_track_icon')), findsNothing);
  });

  testWidgets('line 3 only with a target and «Статус цели»', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('info_line_target')), findsNothing);

    await pump(tester, target: center);
    expect(find.byKey(const Key('info_line_target')), findsOneWidget);
    expect(find.text('→ 0 м 0.0°'), findsOneWidget);

    await pump(tester, target: center, t: toggles({MenuToggle.waypointsTargetStatus: false}));
    expect(find.byKey(const Key('info_line_target')), findsNothing);
  });

  testWidgets('target azimuth uses the selected unit from the crosshair to the target', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: InfoPanel(
              center: const LatLng(0, 0),
              target: const LatLng(0, 1),
              zoom: 6,
              recording: false,
              toggles: toggles(),
              units: const UnitSettings(bearing: BearingUnit.milsWarsaw, bearingPrecision: 0),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('1500 mil'), findsOneWidget);
  });

  testWidgets('everything off hides the whole block', (tester) async {
    await pump(
      tester,
      t: toggles({
        MenuToggle.settingsCenterCoordinates: false,
        MenuToggle.mapsMapScale: false,
        MenuToggle.mapsScaleBar: false,
      }),
    );
    expect(find.byKey(const Key('info_panel')), findsNothing);
  });

  testWidgets('style defaults to white with rounded corners and shadow', (tester) async {
    await pump(tester);
    final box = tester.widget<Container>(find.byKey(const Key('info_panel')));
    final decoration = box.decoration! as BoxDecoration;
    expect(decoration.color, Colors.white);
    expect(decoration.borderRadius, isNotNull);
    expect(decoration.boxShadow, isNotEmpty);
  });

  testWidgets('telemetry wraps instead of overflowing with a large system font on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 640), textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Align(
                alignment: Alignment.topLeft,
                child: InfoPanel(center: center, zoom: 0, recording: true, toggles: toggles()),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('azimuth runs from the crosshair to the target', (tester) async {
    await pump(tester, target: const LatLng(48.99580, 37.81465));
    expect(find.textContaining(' 0.0°'), findsOneWidget);
    await pump(tester, target: const LatLng(46.99580, 37.81465));
    expect(find.textContaining(' 180.0°'), findsOneWidget);
  });
}
