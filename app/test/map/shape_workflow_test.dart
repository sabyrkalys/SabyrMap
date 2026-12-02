import 'dart:async';

import 'package:app/landmarks/map_data/landmark_features.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/shape_style.dart';
import 'package:app/landmarks/services/metadata_editor.dart';
import 'package:app/landmarks/services/shape_defaults.dart';
import 'package:app/map/drawing/shape_dialogs.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/waypoints/waypoint_dialog/waypoint_data.dart';
import 'package:app/waypoints/waypoint_dialog/waypoint_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('circle and area choices preserve the text style, and text choices preserve the radius and fill', () async {
    await rememberShapeChoices(
      const WaypointData(shapeStyle: ShapeStyle(placement: TextPlacement.left)),
      type: LandmarkType.text,
    );
    await rememberShapeChoices(
      const WaypointData(radiusMeters: 3000, radiusInKilometres: true, shapeStyle: ShapeStyle(fill: ShapeFill.solid)),
      type: LandmarkType.circle,
    );
    var remembered = await ShapeDefaultsStore.load();
    expect(remembered.style.placement, TextPlacement.left);
    expect(remembered.style.fill, ShapeFill.solid);
    await rememberShapeChoices(const WaypointData(shapeStyle: ShapeStyle()), type: LandmarkType.area);
    remembered = await ShapeDefaultsStore.load();
    expect(remembered.style.placement, TextPlacement.left);
    expect(remembered.style.fill, ShapeFill.outlined);
    await rememberShapeChoices(
      const WaypointData(
        shapeStyle: ShapeStyle(placement: TextPlacement.right, fill: ShapeFill.solid),
      ),
      type: LandmarkType.text,
    );
    remembered = await ShapeDefaultsStore.load();
    expect(remembered.style.fill, ShapeFill.outlined);
    expect(remembered.style.placement, TextPlacement.right);
    expect(remembered.radiusMeters, 3000);
    expect(remembered.kilometres, isTrue);
  });
  setUpAll(() async {
    final fonts = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await fonts.load();
  });

  Future<List<WaypointData?>> open(
    WidgetTester tester,
    LandmarkType type, {
    Future<bool> Function(WaypointData)? submit,
    double keyboard = 0,
  }) async {
    final result = <WaypointData?>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const AppTextScaler(TextScaler.noScaling),
              viewInsets: EdgeInsets.only(bottom: keyboard),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => result.add(await showShapePropertiesDialog(context, type, onSubmit: submit)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  for (final size in [const Size(360, 640), const Size(640, 1024), const Size(1024, 640), const Size(900, 390)]) {
    for (final type in [LandmarkType.area, LandmarkType.circle, LandmarkType.text]) {
      testWidgets('$type form scrolls and can be cancelled at $size with keyboard', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final results = await open(tester, type, keyboard: size.height < 500 ? 140 : 200);
        expect(find.byKey(Key('${type.name}_dialog')), findsOneWidget);
        expect(find.byKey(const Key('waypoint_dialog_cancel')).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('waypoint_dialog_cancel')));
        await tester.pumpAndSettle();
        expect(results, [null]);
      });
    }
  }

  testWidgets('circle converts comma input and unit changes without changing the distance', (tester) async {
    final results = await open(tester, LandmarkType.circle);
    expect(tester.widget<TextField>(find.byKey(const Key('circle_radius_field'))).controller!.text, '50');
    await tester.enterText(find.byKey(const Key('circle_radius_field')), '2500');
    await tester.tap(find.byKey(const Key('circle_radius_unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('circle_unit_km')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('circle_radius_field'))).controller!.text, '2.5');
    await tester.enterText(find.byKey(const Key('circle_radius_field')), '1,25');
    await tester.tap(find.byKey(const Key('circle_ok')));
    await tester.pumpAndSettle();
    expect(results.single!.radiusMeters, 1250);
    expect(results.single!.radiusInKilometres, isTrue);
  });

  testWidgets('pending save prevents double submission and back; a failed save retains all input', (tester) async {
    final first = Completer<bool>();
    var calls = 0;
    final results = await open(
      tester,
      LandmarkType.text,
      submit: (_) {
        calls++;
        return calls == 1 ? first.future : Future.value(true);
      },
    );
    await tester.enterText(find.byKey(const Key('text_field')), 'Проверка');
    await tester.tap(find.byKey(const Key('text_ok')));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls, 1);
    expect(find.byKey(const Key('text_dialog')), findsOneWidget);
    first.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('text_field'))).controller!.text, 'Проверка');
    await tester.tap(find.byKey(const Key('text_ok')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(results.single!.name, 'Проверка');
  });

  test('all six text styles control point/name and anchor; legacy size and rotation survive editing', () {
    for (final placement in TextPlacement.values) {
      final style = ShapeStyle(placement: placement);
      final object = TextObject(
        location: const LandmarkLocation(latitude: 48, longitude: 37),
        text: 'Имя',
        userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.styleKey: style.encode()}),
      );
      final features = LandmarkFeatures.of('/text.lbl', object);
      final roles = features.map((f) => (f['properties'] as Map)['role']).toList();
      expect(roles.contains('point'), style.showsPoint);
      expect(roles.contains('label'), style.showsName);
      if (style.showsName) {
        expect((features.last['properties'] as Map)['text_anchor'], style.anchor);
      }
    }
    final original = TextObject(
      location: const LandmarkLocation(latitude: 48, longitude: 37),
      text: 'Надпись',
      userMetadata: LandmarkMetadata(
        entries: {
          'name': 'Название файла',
          'text_size': 24,
          'rotation': 30,
          'custom': 'keep',
          'style': LandmarkMetadata.encodeStyle({'unrelated': true}),
        },
      ),
    );
    final edited =
        applyShapeProperties(
              original,
              const WaypointData(
                name: 'Надпись',
                shapeStyle: ShapeStyle(placement: TextPlacement.left),
              ),
              const MetadataEditor(),
            )
            as TextObject;
    expect(edited.text, 'Надпись');
    expect(edited.userMetadata.name, 'Название файла');
    expect(edited.userMetadata.entries['text_size'], 24);
    expect(edited.userMetadata.entries['rotation'], 30);
    expect(edited.userMetadata.entries['custom'], 'keep');
    expect(edited.userMetadata.style!['unrelated'], isTrue);
    expect(ShapeStyle.fromMetadata(edited.userMetadata).placement, TextPlacement.left);
  });

  test('fill styles are exported to the map and area properties preserve every polygon and hole', () {
    const ring = [
      LandmarkLocation(latitude: 48, longitude: 37),
      LandmarkLocation(latitude: 48.01, longitude: 37),
      LandmarkLocation(latitude: 48, longitude: 37.01),
    ];
    final original = AreaObject(
      polygons: const [
        AreaPolygon(outline: ring, holes: [ring]),
        AreaPolygon(outline: ring),
      ],
    );
    final next =
        applyShapeProperties(
              original,
              const WaypointData(
                name: 'Район',
                shapeStyle: ShapeStyle(fill: ShapeFill.solid),
              ),
              const MetadataEditor(),
            )
            as AreaObject;
    expect(next.polygons, original.polygons);
    expect((LandmarkFeatures.of('/area.are', next).first['properties'] as Map)['fill_opacity'], 1);
  });
}
