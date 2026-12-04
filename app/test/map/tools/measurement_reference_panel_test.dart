import 'dart:io';
import 'dart:ui' as ui;
import 'package:app/map/tools/measurement_panel.dart';
import 'package:app/navigation/measure/measure_state.dart';
import 'package:app/landmarks/models/landmark_location.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Roboto');
    for (final name in ['Regular', 'Medium', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$name.ttf'));
    }
    await font.load();
    final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final width in [320.0, 640.0, 1024.0]) {
    testWidgets('distance panel follows measured reference dimensions at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final actions = <String>[];
      final boundaryKey = GlobalKey();
      final state = MeasureState(
        name: 'Измерение 13',
        points: List.filled(7, const LandmarkLocation(latitude: 0, longitude: 0)),
        totalDistanceMeters: 14580,
        panelVisible: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const AppTextScaler(TextScaler.noScaling)),
            child: child!,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: RepaintBoundary(
                key: boundaryKey,
                child: MeasurementPanel(
                  state: state,
                  onPosition: () => actions.add('position'),
                  onDelete: () => actions.add('delete'),
                  onSave: () => actions.add('save'),
                  onSearch: () => actions.add('search'),
                  onHelp: () => actions.add('help'),
                  onClear: () => actions.add('clear'),
                  onClose: () => actions.add('close'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('measurement_panel'))).height, 122);
      expect(find.text('7 точ.\u00a0\u00a0\u00a014,58\u202fкм'), findsOneWidget);
      expect(find.text('ПОЗИЦИЯ'), findsOneWidget);
      expect(find.text('УДАЛИТЬ'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      final check = find.descendant(of: find.byKey(const Key('measurement_save')), matching: find.byType(Icon));
      expect(tester.widget<Icon>(check).icon, Icons.check);
      expect(tester.widget<Text>(find.text('Измерение 13')).style!.fontStyle, FontStyle.italic);
      for (final key in ['position', 'delete', 'search', 'help', 'save']) {
        await tester.tap(find.byKey(Key('measurement_$key')));
      }
      expect(actions, ['position', 'delete', 'search', 'help', 'save']);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      final output = Platform.environment['MEASUREMENT_PREVIEW_DIR'];
      if (output != null && width == 640) {
        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final rendered = await boundary.toImage(pixelRatio: 2.5);
          final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);
          await File('$output/panel-proposed.png').writeAsBytes(bytes!.buffer.asUint8List());
          rendered.dispose();
        });
      }
    });
  }
}
