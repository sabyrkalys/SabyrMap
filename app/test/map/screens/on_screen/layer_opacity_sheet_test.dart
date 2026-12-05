import 'package:app/map/screens/on_screen/layer_opacity_sheet.dart';
import 'package:app/map/services/layer_manager.dart';
import 'package:app/map/screens/on_screen/layer_blending_dialog.dart';
import 'package:app/map/state/map_layers_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  final h = LayersHarness();

  Future<Slider> open(WidgetTester tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.tap(find.byKey(const Key('layer_opacity_yandex-hybrid')));
    await tester.pumpAndSettle();
    return tester.widget<Slider>(find.byKey(const Key('opacity_slider')));
  }

  testWidgets('starts at the current opacity, with 0\u202f% and 100\u202f% marks', (tester) async {
    final slider = await open(tester);
    expect(slider.value, 75);
    expect(find.text('Непрозрачность · Яндекс Гибрид'), findsOneWidget);
    expect(find.text('0\u202f%'), findsOneWidget);
    expect(find.text('100\u202f%'), findsOneWidget);
    expect(find.text('75\u202f%'), findsOneWidget);
  });

  testWidgets('dragging changes the map at once; letting go stores the value', (tester) async {
    final slider = await open(tester);
    slider.onChanged!(40);
    await tester.pumpAndSettle();
    expect(h.host.opacities[LayerManager.layerIdOf('yandex-hybrid')], 0.4);
    expect(find.text('40\u202f%'), findsOneWidget);
    slider.onChangeEnd!(40);
    await tester.pumpAndSettle();
    expect(h.state.overlays.single.opacity, 0.4);
    expect(h.store.saved!.overlays.single.opacity, 0.4);
    await tester.tap(find.byKey(const Key('opacity_done')));
    await tester.pumpAndSettle();
    expect(find.text('40\u202f% непрозрачн.'), findsOneWidget);
  });

  testWidgets('the close button closes the sheet', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('opacity_done')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsNothing);
  });
  testWidgets('blending shows all six original options as unavailable', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('opacity_blending')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerBlendingDialog), findsOneWidget);
    for (final name in [
      'Нормальный (по умолчанию)',
      'Замена светлым',
      'Экран',
      'Перекрытие',
      'Умножение',
      'Затемнение',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Функции в разработке'), findsOneWidget);
    await tester.tap(find.text('Умножение'));
    await tester.pumpAndSettle();
    expect(h.container.read(layerLooksProvider)['yandex-hybrid'], isNull);
    expect(find.byType(LayerBlendingDialog), findsOneWidget);
    await tester.tap(find.text('ОТМЕНА'));
    await tester.pumpAndSettle();
    expect(find.byType(LayerBlendingDialog), findsNothing);
    expect(find.byType(LayerOpacitySheet), findsOneWidget);
  });

  for (final size in [const Size(640, 1024), const Size(1024, 640), const Size(360, 800), const Size(800, 360)]) {
    testWidgets('opacity stays compact at the bottom in $size', (tester) async {
      await h.pump(tester, saved: stateWith(const [hybridLayer]), viewport: size);
      await tester.tap(find.byKey(const Key('layer_opacity_yandex-hybrid')));
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byKey(const Key('opacity_panel')));
      expect(panel.width, size.width);
      expect(panel.bottom, size.height);
      expect(panel.height, lessThanOrEqualTo(110));
      expect(find.byTooltip('Помощь'), findsOneWidget);
      expect(find.byTooltip('Режим смешивания слоёв'), findsOneWidget);
      expect(find.byTooltip('Закрыть'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
