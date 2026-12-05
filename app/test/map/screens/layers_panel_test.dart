import 'package:app/map/screens/available_maps_screen.dart';
import 'package:app/map/screens/layers_panel.dart';
import 'package:app/map/screens/on_screen/favorite_set_save_dialog.dart';
import 'package:app/map/screens/on_screen/layer_context_menu.dart';
import 'package:app/map/screens/on_screen/layer_opacity_sheet.dart';
import 'package:app/map/services/layer_manager.dart';
import 'dart:io';

import 'package:app/map/screens/on_screen/on_screen_layer_row.dart';
import 'package:app/map/services/map_previews.dart';
import 'package:app/map/state/map_layers_controller.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'on_screen/harness.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Roboto');
    for (final name in ['Regular', 'Medium', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$name.ttf'));
    }
    await font.load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  final h = LayersHarness();

  List<String> rowTitles(WidgetTester tester) => [
    for (final finder in [find.text('OSM Standard Raster'), find.text('Яндекс Гибрид'), find.text('Базовая карта')])
      if (finder.evaluate().isNotEmpty) '${tester.getTopLeft(finder.first).dy}',
  ];

  testWidgets('layers top → bottom, then the map (eye, no opacity button), then the base map', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer, osmLayer]));
    expect(find.byType(LayersPanel), findsOneWidget);
    expect(find.text('Карты на экране'), findsOneWidget);
    final osmY = tester.getTopLeft(find.text('OSM Standard Raster')).dy;
    final hybridY = tester.getTopLeft(find.text('Яндекс Гибрид')).dy;
    final baseY = tester.getTopLeft(find.text('Базовая карта')).dy;
    expect(osmY < hybridY && hybridY < baseY, isTrue, reason: rowTitles(tester).join(' '));
    expect(find.text('OpenFreeMap Liberty'), findsOneWidget);
    final baseRow = find.byKey(const Key('layer_base_row'));
    expect(find.descendant(of: baseRow, matching: find.byIcon(Icons.visibility)), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('layer_world_row')), matching: find.byIcon(Icons.visibility)),
      findsNothing,
    );
    expect(find.descendant(of: baseRow, matching: find.byIcon(Icons.layers_outlined)), findsNothing);
    expect(find.descendant(of: baseRow, matching: find.byIcon(Icons.more_vert)), findsOneWidget);
  });

  testWidgets('row: «N % непрозрачн.», the eye hides the layer and changes its icon', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    expect(find.text('75\u202f% непрозрачн.'), findsOneWidget);
    final eye = find.byKey(const Key('layer_visible_yandex-hybrid'));
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility)), findsOneWidget);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(h.state.overlays.single.visible, isFalse);
    expect(h.host.opacities[LayerManager.layerIdOf('yandex-hybrid')], 0);
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility_off)), findsOneWidget);
  });

  testWidgets('the layers icon and a tap on the row hide the panel behind the opacity sheet; ✓ brings it back', (
    tester,
  ) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.tap(find.byKey(const Key('layer_opacity_yandex-hybrid')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsOneWidget);
    expect(find.byType(LayersPanel), findsNothing);
    await tester.tap(find.byKey(const Key('opacity_done')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsNothing);
    expect(find.byType(LayersPanel), findsOneWidget);

    await tester.tap(find.text('Яндекс Гибрид'));
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsOneWidget);
    expect(find.byType(LayersPanel), findsNothing);
  });

  testWidgets('three dots open the layer menu, also for the base map', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.tap(find.byKey(const Key('layer_menu_yandex-hybrid')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerContextMenu), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer_menu_cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layer_menu_base')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerContextMenu), findsOneWidget);
    expect(find.text('OpenFreeMap Liberty'), findsNWidgets(2)); // строка и заголовок меню
  });

  testWidgets('header: the cross closes the panel', (tester) async {
    await h.pump(tester);
    await tester.tap(find.byKey(const Key('layers_header_close')));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsNothing);
  });

  testWidgets('header: the map icon closes the panel and opens the available maps', (tester) async {
    await h.pump(tester);
    await tester.tap(find.byKey(const Key('layers_header_maps')));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsNothing);
    expect(find.byType(AvailableMapsScreen), findsOneWidget);
  });

  testWidgets('header: the bookmark saves the screen as a favourite set', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.tap(find.byKey(const Key('layers_header_save')));
    await tester.pumpAndSettle();
    expect(find.byType(FavoriteSetNameDialog), findsOneWidget);
    await tester.enterText(find.byKey(const Key('favorite_set_name')), ' Гибрид ');
    await tester.tap(find.byKey(const Key('favorite_set_ok')));
    await tester.pumpAndSettle();
    final preset = h.state.presets.single;
    expect(preset.name, 'Гибрид');
    expect(preset.baseSourceId, 'ofm-liberty');
    expect(preset.overlays.single.sourceId, 'yandex-hybrid');
    expect(find.text('Набор сохранён'), findsOneWidget);
  });

  testWidgets('a long press on a layer or on the base map opens the layer menu', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.longPress(find.text('Яндекс Гибрид'));
    await tester.pumpAndSettle();
    expect(find.byType(LayerContextMenu), findsOneWidget);
    expect(find.byType(LayersPanel), findsOneWidget, reason: 'the menu opens over the panel');
    await tester.tap(find.byKey(const Key('layer_menu_cancel')));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Базовая карта'));
    await tester.pumpAndSettle();
    expect(find.byType(LayerContextMenu), findsOneWidget);
    expect(find.byType(AvailableMapsScreen), findsNothing);
  });

  testWidgets('dragging a layer by its ≡ handle reorders the map (top of the list = top of the map)', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer, osmLayer]));
    expect(find.byIcon(Icons.drag_handle), findsNothing);
    expect(
      find.byType(ReorderableDragStartListener),
      findsNWidgets(4),
      reason: 'two layers, the orthophotos (the harness catalog always has one) and the map',
    );
    // Сверху вниз: Ортофотопланы, OSM, затем Гибрид. Тянем Гибрид за ручку наверх.
    final handle = find.byKey(const Key('layer_drag_yandex-hybrid'));
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await gesture.moveBy(const Offset(0, -200), timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -50));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(h.state.overlays.map((l) => l.sourceId), ['osm-standard', 'yandex-hybrid']);
  });

  testWidgets('moving a layer down the list puts it right below its new neighbour', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer, osmLayer]));
    // List index 0 is the orthophotos row (the harness catalog always has
    // one, above every layer by default); 1 and 2 are OSM and Гибрид.
    tester.widget<ReorderableListView>(find.byType(ReorderableListView)).onReorderItem!(1, 2);
    await tester.pumpAndSettle();
    expect(h.state.overlays.map((l) => l.sourceId), ['osm-standard', 'yandex-hybrid']);
  });

  testWidgets('orthophotos: above the layers by default, now draggable too; its eye is the map switch', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    const key = MapStateNotifier.orthophotosKey;
    expect(find.text('Ортофотопланы'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Ортофотопланы')).dy < tester.getTopLeft(find.text('Яндекс Гибрид')).dy, isTrue);
    expect(find.byKey(const Key('layer_drag_$key')), findsOneWidget);
    final eye = find.byKey(const Key('layer_visible_$key'));
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility_off)), findsOneWidget);

    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(h.state.orthophotosOn, isTrue);
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility)), findsOneWidget);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(h.state.orthophotosOn, isFalse);
  });

  testWidgets('orthophotos: the slider sets the opacity of all of them', (tester) async {
    await h.pump(tester);
    await tester.tap(find.text('Ортофотопланы'));
    await tester.pumpAndSettle();
    expect(find.text('Непрозрачность · Ортофотопланы'), findsOneWidget);
    tester.widget<Slider>(find.byKey(const Key('opacity_slider'))).onChangeEnd!(60);
    await tester.pumpAndSettle();
    expect(h.state.orthophotoOpacity, 0.6);
  });

  testWidgets('orthophotos: the menu changes their look and moves them, but has no compare', (tester) async {
    await h.pump(tester);
    await tester.tap(find.byKey(const Key('layer_menu_${MapStateNotifier.orthophotosKey}')));
    await tester.pumpAndSettle();
    bool enabled(String key) =>
        tester.widget<InkWell>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(InkWell)).first).onTap !=
        null;
    for (final key in ['layer_menu_remove', 'layer_menu_force_refresh']) {
      expect(enabled(key), isFalse, reason: key);
    }
    // Сравнивать нечего: ортофотопланы — группа территорий, а не один слой
    // с адресом в каталоге.
    for (final key in ['layer_menu_compare']) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
    for (final key in [
      'layer_menu_details',
      'layer_menu_remove_others',
      'layer_menu_opacity',
      'layer_menu_color',
      'layer_menu_invert',
      'layer_menu_move_up',
    ]) {
      expect(enabled(key), isTrue, reason: key);
    }
    await tester.tap(find.byKey(const Key('layer_menu_invert')));
    await tester.pumpAndSettle();
    expect(h.container.read(layerLooksProvider)[MapStateNotifier.orthophotosKey]!.color.inverted, isTrue);
  });

  testWidgets('the built-in base map is the last row; its opacity is set and kept', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    final mapY = tester.getTopLeft(find.byKey(const Key('layer_base_row'))).dy;
    final worldY = tester.getTopLeft(find.byKey(const Key('layer_world_row'))).dy;
    expect(mapY < worldY, isTrue);
    expect(
      find.descendant(of: find.byKey(const Key('layer_base_row')), matching: find.text('100\u202f% непрозрачн.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('layer_world_row')), matching: find.text('100\u202f% непрозрачн.')),
      findsOneWidget,
    );

    await tester.tap(find.text('Базовая карта'));
    await tester.pumpAndSettle();
    expect(find.text('Непрозрачность · Базовая карта'), findsOneWidget);
    tester.widget<Slider>(find.byKey(const Key('opacity_slider'))).onChangeEnd!(30);
    await tester.pumpAndSettle();
    expect(h.state.worldOpacity, 0.3);
    expect(h.store.saved!.worldOpacity, 0.3);
  });

  testWidgets('the map row has an eye that hides the chosen map (remembered); the base map has a picture', (
    tester,
  ) async {
    await h.pump(tester);
    final eye = find.byKey(const Key('layer_base_visible'));
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility)), findsOneWidget);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(h.state.mapVisible, isFalse);
    expect(h.store.saved!.mapVisible, isFalse);
    expect(find.descendant(of: eye, matching: find.byIcon(Icons.visibility_off)), findsOneWidget);
    await tester.tap(eye);
    await tester.pumpAndSettle();
    expect(h.state.mapVisible, isTrue);

    final ink = tester.widget<Ink>(
      find.descendant(of: find.byKey(const Key('layer_world_row')), matching: find.byType(Ink)).first,
    );
    expect(((ink.decoration! as BoxDecoration).image!.image as AssetImage).assetName, 'assets/base/world_preview.jpg');
  });

  testWidgets('the world map menu offers only details', (tester) async {
    await h.pump(tester, saved: stateWith(const [hybridLayer]));
    await tester.tap(find.byKey(const Key('layer_menu_world')));
    await tester.pumpAndSettle();
    bool enabled(String key) =>
        tester.widget<InkWell>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(InkWell)).first).onTap !=
        null;
    expect(enabled('layer_menu_details'), isTrue);
    for (final key in ['layer_menu_opacity', 'layer_menu_remove', 'layer_menu_color', 'layer_menu_invert']) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
    for (final key in ['layer_menu_compare', 'layer_menu_remove_others', 'layer_menu_move_up']) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
  });

  testWidgets('available maps remain accessible from the header without an extra footer', (tester) async {
    await h.pump(tester);
    expect(find.byKey(const Key('layers_add')), findsNothing);
    await tester.tap(find.byKey(const Key('layers_header_maps')));
    await tester.pumpAndSettle();
    expect(find.byType(AvailableMapsScreen), findsOneWidget);
  });

  testWidgets('the selected map opens opacity and retains the chosen value', (tester) async {
    await h.pump(tester);
    await tester.tap(find.byKey(const Key('layer_base_row')));
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsOneWidget);
    tester.widget<Slider>(find.byKey(const Key('opacity_slider'))).onChangeEnd!(45);
    await tester.pumpAndSettle();
    expect(h.state.mapOpacity, .45);
    await tester.tap(find.byKey(const Key('opacity_done')));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsOneWidget);
  });

  testWidgets('rows have the map picture as a pale background; without one they stay white', (tester) async {
    await h.pump(
      tester,
      saved: stateWith(const [hybridLayer, osmLayer]),
      overrides: [
        mapPreviewProvider.overrideWith(
          (ref, source) async => source.id == 'osm-standard' ? null : File('/no/${source.id}.jpg'),
        ),
      ],
    );
    DecorationImage? backgroundOf(Finder row) {
      final ink = tester.widget<Ink>(find.descendant(of: row, matching: find.byType(Ink)).first);
      return (ink.decoration as BoxDecoration?)?.image;
    }

    final rows = find.byType(LayerRowBackground);
    final hybrid = find.ancestor(of: find.text('Яндекс Гибрид'), matching: rows);
    final osmRow = find.ancestor(of: find.text('OSM Standard Raster'), matching: rows);
    final base = find.byKey(const Key('layer_base_row'));
    expect((backgroundOf(hybrid)!.image as FileImage).file.path, '/no/yandex-hybrid.jpg');
    expect(backgroundOf(hybrid)!.opacity, LayerRowBackground.previewOpacity);
    expect((backgroundOf(base)!.image as FileImage).file.path, '/no/ofm-liberty.jpg');
    expect(backgroundOf(osmRow), isNull);
  });
  for (final viewport in [const Size(640, 1024), const Size(1024, 640), const Size(320, 570), const Size(640, 360)]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('reference panel layout at $viewport, text scale $scale', (tester) async {
        await h.pump(
          tester,
          saved: stateWith(const [hybridLayer]),
          withOrthophotos: false,
          viewport: viewport,
          theme: AppTheme.light,
          textScaler: AppTextScaler(TextScaler.linear(scale)),
        );
        final panel = tester.getRect(find.byKey(const Key('on_screen_layers_panel')));
        final header = tester.getRect(find.byKey(const Key('layers_header')));
        expect(panel.right, viewport.width);
        expect(panel.bottom, viewport.height);
        expect(header.height, 36);
        expect(header.width, panel.width);
        if (viewport.width > viewport.height) {
          expect(panel, Rect.fromLTWH(viewport.width / 2, 0, viewport.width / 2, viewport.height));
        } else {
          expect(panel.width, viewport.width);
          expect(panel.height, lessThanOrEqualTo(viewport.height * .6));
          if (scale == 1) expect(panel.height, closeTo(245.6, 2));
        }
        expect(find.byIcon(Icons.drag_handle), findsNothing);
        expect(find.byIcon(Icons.filter_none), findsNWidgets(2));
        expect(find.byKey(const Key('layers_add')), findsNothing);
        final base = find.byKey(const Key('layer_base_row'));
        final surface = find.descendant(of: base, matching: find.byType(Material)).first;
        final row = tester.getRect(surface);
        expect(row.left, closeTo(panel.left + 11.2, .1));
        expect(row.right, closeTo(panel.right - 11.2, .1));
        if (scale == 1) expect(row.height, closeTo(52.8, 1));
        final title = find.descendant(of: base, matching: find.text('OpenFreeMap Liberty'));
        expect(tester.widget<Text>(title).textAlign, TextAlign.right);
        expect(tester.getRect(title).right, closeTo(row.right - 80, .1));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
