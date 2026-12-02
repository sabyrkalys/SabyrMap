import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/tools/map_search_dialog.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/waypoints/waypoint_dialog/coords_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';

void main() {
  late ServicesFixture fixture;

  setUp(() async {
    fixture = await ServicesFixture.create();
  });

  tearDown(() async => fixture.dispose());

  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('map search remains usable at $size with the keyboard', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 155);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: MapSearchDialog(index: fixture.services.index, system: CoordsSystem.sk42),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('map_search_mode_sk42'))).selected, isTrue);
      final input = find.byKey(const Key('map_search_coordinates'));
      await tester.ensureVisible(input);
      await tester.enterText(input, 'invalid');
      await tester.pumpAndSettle();
      final go = find.byKey(const Key('map_search_go'));
      await tester.ensureVisible(go);
      await tester.tap(go);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Проверьте координаты и выбранную систему.'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search by name finds a local waypoint and returns the selected result', (tester) async {
    const point = WaypointObject(
      location: LandmarkLocation(longitude: -0.125, latitude: 51.5),
      userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: 'Search fixture'}),
    );
    final path = (await tester.runAsync(() => fixture.services.repository.save(LandmarkFile.of(point))))!;
    Object? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<Object>(
                  context: context,
                  builder: (_) =>
                      MapSearchDialog(index: fixture.services.index, system: CoordsSystem.wgs84, byName: true),
                );
              },
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('map_search_name'));
    await tester.enterText(input, '  FIXTURE ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search fixture'));
    await tester.pumpAndSettle();
    expect(result, same(fixture.services.index.byPath(path)));
  });
}
