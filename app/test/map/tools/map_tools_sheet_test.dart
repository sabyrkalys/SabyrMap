import 'package:app/l10n/app_localizations.dart';
import 'package:app/map/tools/map_tool.dart';
import 'package:app/map/tools/map_tools_sheet.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await fonts.load();
  });

  Future<List<MapTool?>> open(WidgetTester tester, {double textScale = 1}) async {
    final selected = <MapTool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: AppTextScaler(TextScaler.linear(textScale))),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => selected.add(await showMapToolsSheet(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return selected;
  }

  Future<void> scrollTo(WidgetTester tester, MapTool tool) => tester.scrollUntilVisible(
    find.byKey(Key('map_tool_${tool.name}')),
    180,
    scrollable: find.descendant(of: find.byKey(const Key('map_tools_list')), matching: find.byType(Scrollable)),
  );

  testWidgets('tablet shows the complete reference menu with indented child tools', (tester) async {
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    const titles = [
      'Поиск на карте',
      'Поиск по имени',
      'Спроектировать местоположение',
      'Автомаршрутизация',
      'Быстрая маршрутизация',
      'Измерение',
      'Уклон',
      'Оповещение о сближении',
      'Информация',
      'Открыть с помощью',
      'Поделиться',
      'Копировать',
    ];
    for (final title in titles) {
      expect(find.text(title).hitTestable(), findsOneWidget);
    }
    for (var i = 1; i < titles.length; i++) {
      expect(tester.getTopLeft(find.text(titles[i])).dy, greaterThan(tester.getTopLeft(find.text(titles[i - 1])).dy));
    }
    expect(
      tester.getTopLeft(find.text('Поиск по имени')).dx,
      greaterThan(tester.getTopLeft(find.text(titles.first)).dx),
    );
    expect(tester.widget<Text>(find.text('Спроектировать местоположение')).style!.fontStyle, FontStyle.italic);
    expect(find.text('КООРДИНАТЫ ЦЕНТРА ЭКРАНА'), findsOneWidget);
    expect(find.text('Измерить расстояние и азимут между точками.'), findsOneWidget);
    final rect = tester.getRect(find.byKey(const Key('map_tools_sheet')));
    expect(rect.width, closeTo(548, 1));
    // Measured on the reference tablet: 786 dp tall, 55.2 dp description rows,
    // 48 dp nested rows and 52 dp coordinate actions.
    expect(rect.height, closeTo(786, 1));
    expect(tester.getSize(find.byKey(const Key('map_tool_mapSearch'))).height, closeTo(55.2, .2));
    expect(tester.getSize(find.byKey(const Key('map_tool_nameSearch'))).height, 48);
    expect(tester.getSize(find.byKey(const Key('map_tool_info'))).height, 52);
    expect(rect.center, const Offset(320, 512));
    expect(find.byKey(const Key('map_tools_cancel')).hitTestable(), findsOneWidget);
  });

  for (final (size, scale) in [
    (const Size(360, 640), 1.0),
    (const Size(1024, 640), 1.0),
    (const Size(900, 390), 1.0),
    (const Size(320, 480), 1.6),
  ]) {
    testWidgets('scrolls to coordinate actions and keeps cancel reachable at $size, scale $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final selected = await open(tester, textScale: scale);
      final cancel = find.byKey(const Key('map_tools_cancel'));
      expect(cancel.hitTestable(), findsOneWidget);
      final cancelBeforeScroll = tester.getRect(cancel);
      await scrollTo(tester, MapTool.copy);
      expect(find.byKey(const Key('map_tool_copy')).hitTestable(), findsOneWidget);
      expect(tester.getRect(cancel), cancelBeforeScroll);
      expect(tester.takeException(), isNull);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(selected, [null]);
      expect(find.byKey(const Key('map_tools_sheet')), findsNothing);
    });
  }

  for (final tool in [MapTool.nameSearch, MapTool.measure, MapTool.info, MapTool.copy]) {
    testWidgets('selecting $tool returns that entry and closes the picker', (tester) async {
      final selected = await open(tester);
      await scrollTo(tester, tool);
      await tester.tap(find.byKey(Key('map_tool_${tool.name}')));
      await tester.pumpAndSettle();
      expect(selected, [tool]);
      expect(find.byKey(const Key('map_tools_sheet')), findsNothing);
    });
  }

  testWidgets('a tap outside dismisses without selecting an entry', (tester) async {
    final selected = await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(selected, [null]);
  });

  testWidgets('system back dismisses without selecting an entry', (tester) async {
    final selected = await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(selected, [null]);
  });
}
