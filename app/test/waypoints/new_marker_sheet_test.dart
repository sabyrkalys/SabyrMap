import 'package:app/theme/app_theme.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/waypoints/new_marker/marker_type.dart';
import 'package:app/waypoints/new_marker/marker_type_item.dart';
import 'package:app/waypoints/new_marker/new_marker_sheet.dart';
import 'package:app/waypoints/new_marker/section_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final fonts = FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    await fonts.load();
  });

  /// Opens the sheet from a button and records what it completes with.
  Future<List<MarkerType?>> open(WidgetTester tester, {bool settle = true, double textScale = 1}) async {
    final results = <MarkerType?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: AppTextScaler(TextScaler.linear(textScale))),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => results.add(await showNewMarkerSheet(context)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return results;
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) => tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.descendant(of: find.byKey(const Key('new_marker_sheet')), matching: find.byType(Scrollable)),
  );

  for (final viewport in [const Size(360, 640), const Size(640, 1024), const Size(1024, 640), const Size(900, 390)]) {
    testWidgets('picker fades at a fixed center and scales with $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, settle: false);
      final sheet = find.byKey(const Key('new_marker_sheet'));
      final startingRect = tester.getRect(sheet);
      final fade = find.ancestor(of: sheet, matching: find.byType(FadeTransition)).first;
      double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
      expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 50));
      expect(opacity(), inExclusiveRange(0.0, 1.0));
      expect(tester.getRect(sheet), startingRect);
      await tester.pumpAndSettle();
      final rect = tester.getRect(sheet);
      expect(rect, startingRect);
      expect(rect.center.dx, closeTo(viewport.width / 2, 0.1));
      expect(rect.center.dy, closeTo(viewport.height / 2, 0.1));
      expect(rect.width, closeTo(viewport.shortestSide * .86, 0.1));
      expect(rect.top, greaterThanOrEqualTo(viewport.shortestSide * .047 - 0.1));
      expect(find.byKey(const Key('new_marker_cancel')).hitTestable(), findsOneWidget);
    });
  }

  test('17 types: 9 local marks, then 8 tools', () {
    expect(markerTypes.where((t) => t.category == MarkerCategory.local).map((t) => t.title), [
      'Путевая точка',
      'Фототочка',
      'Аудиоточка',
      'Набор точек',
      'Маршрут',
      'Путь',
      'Область',
      'Круг',
      'Текст',
    ]);
    expect(markerTypes.where((t) => t.category == MarkerCategory.tool).map((t) => t.title), [
      'Поиск на карте',
      'Поиск по имени',
      'Спроектировать местоположение',
      'Автомаршрутизация',
      'Быстрая маршрутизация',
      'Измерение',
      'Уклон',
      'Оповещение о сближении',
    ]);
    expect(markerTypes.map((t) => t.id).toSet(), hasLength(markerTypes.length));
  });

  testWidgets('title, both sections in order, subtitles only where given', (tester) async {
    await open(tester);

    expect(find.text('Новая метка'), findsOneWidget);
    expect(find.text('ЛОКАЛЬНЫЕ МЕТКИ'), findsOneWidget);
    expect(find.text('Создать путевую точку на карте.'), findsOneWidget);
    final photoRow = find.byKey(const Key('marker_type_photo'));
    expect(find.descendant(of: photoRow, matching: find.byType(Text)), findsOneWidget);

    await scrollTo(tester, find.text('ИНСТРУМЕНТЫ'));
    expect(
      tester.getTopLeft(find.text('ИНСТРУМЕНТЫ')).dy,
      greaterThan(tester.getTopLeft(find.byKey(const Key('marker_type_text'))).dy),
    );
  });

  testWidgets('every row looks the same: one icon colour, nothing disabled', (tester) async {
    await open(tester);
    final colors = tester.widgetList<Icon>(
      find.descendant(of: find.byType(MarkerTypeItem), matching: find.byType(Icon)),
    );
    expect(colors.map((i) => i.color).toSet(), {MarkerTypeItem.iconColor});
    for (final item in tester.widgetList<InkWell>(
      find.descendant(of: find.byType(MarkerTypeItem), matching: find.byType(InkWell)),
    )) {
      expect(item.onTap, isNotNull);
    }
  });

  testWidgets('photo and audio are shown indented under the waypoint', (tester) async {
    await open(tester);
    final waypoint = find.text('Путевая точка');
    final photo = find.text('Фототочка');
    final audio = find.text('Аудиоточка');
    final next = find.text('Набор точек');
    expect(tester.getTopLeft(photo).dy, greaterThan(tester.getTopLeft(waypoint).dy));
    expect(tester.getTopLeft(audio).dy, greaterThan(tester.getTopLeft(photo).dy));
    expect(tester.getTopLeft(next).dy, greaterThan(tester.getTopLeft(audio).dy));
    expect(tester.getTopLeft(photo).dx, greaterThan(tester.getTopLeft(waypoint).dx));
    expect(tester.getTopLeft(audio).dx, tester.getTopLeft(photo).dx);
    expect(tester.getTopLeft(next).dx, tester.getTopLeft(waypoint).dx);
  });

  testWidgets('reference row heights and title-description spacing survive app text scaling', (tester) async {
    tester.view.physicalSize = const Size(1600, 2560);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await open(tester);
    for (final type in markerTypes) {
      final row = find.byKey(Key('marker_type_${type.id}'));
      expect(tester.getSize(row).height, closeTo(type.subtitle == null ? 48 : 55.2, .2), reason: type.title);
    }
    final title = find.text('Путевая точка');
    final subtitle = find.text('Создать путевую точку на карте.');
    expect(tester.getTopLeft(subtitle).dy, closeTo(tester.getBottomLeft(title).dy, .1));
    expect(
      tester.getTopLeft(title).dy - tester.getTopLeft(find.byKey(const Key('marker_type_waypoint'))).dy,
      closeTo(8, .2),
    );
    final text = tester.widget<Text>(subtitle);
    expect(text.style!.fontStyle, FontStyle.italic);
    final scaler = MediaQuery.textScalerOf(tester.element(subtitle));
    expect(scaler.scale(text.style!.fontSize!), closeTo(14, .01));
    for (final section in find.byType(SectionHeader).evaluate()) {
      expect(tester.getSize(find.byWidget(section.widget)).height, closeTo(36.4, .1));
    }
    expect(tester.getTopLeft(find.text('Поиск по имени')).dx - tester.getTopLeft(find.text('Поиск на карте')).dx, 32);
    expect(
      tester.getTopLeft(find.text('Спроектировать местоположение')).dx,
      tester.getTopLeft(find.text('Поиск по имени')).dx,
    );
    expect(
      tester.getTopLeft(find.text('Быстрая маршрутизация')).dx - tester.getTopLeft(find.text('Автомаршрутизация')).dx,
      32,
    );
  });

  testWidgets('large system text wraps without overflow and cancel stays fixed during scrolling', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, textScale: 1.6);
    final cancel = find.byKey(const Key('new_marker_cancel'));
    final cancelBounds = tester.getRect(cancel);
    await scrollTo(tester, find.text('Оповещение о сближении'));
    expect(find.text('Оповещение о сближении').hitTestable(), findsOneWidget);
    expect(tester.getRect(cancel), cancelBounds);
    expect(cancel.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a row closes the sheet with that type', (tester) async {
    final results = await open(tester);
    await tester.tap(find.text('Путевая точка'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('new_marker_sheet')), findsNothing);
    expect(results.single?.id, MarkerTypeIds.waypoint);
  });

  testWidgets('the list scrolls down to the last tool', (tester) async {
    tester.view.physicalSize = const Size(1080, 1600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final results = await open(tester);

    await scrollTo(tester, find.text('Оповещение о сближении'));
    await tester.tap(find.text('Оповещение о сближении'));
    await tester.pumpAndSettle();
    expect(results.single?.id, 'proximity_alert');
  });

  testWidgets('«ОТМЕНА» closes the sheet with null', (tester) async {
    final results = await open(tester);
    await scrollTo(tester, find.byKey(const Key('new_marker_cancel')));
    final cancel = tester.widget<TextButton>(find.byKey(const Key('new_marker_cancel')));
    expect(cancel.style!.foregroundColor!.resolve({}), NewMarkerSheet.cancelColor);

    await tester.tap(find.byKey(const Key('new_marker_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new_marker_sheet')), findsNothing);
    expect(results, [null]);
  });

  testWidgets('the rows come from the list it is given', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const AppTextScaler(TextScaler.noScaling)),
          child: child!,
        ),
        home: Scaffold(
          body: NewMarkerSheet(
            onMarkerTypeSelected: (_) {},
            types: const [
              MarkerType(id: 'a', title: 'Одна', icon: Icons.star, category: MarkerCategory.local),
              MarkerType(id: 'b', title: 'Другая', icon: Icons.star, category: MarkerCategory.tool),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(MarkerTypeItem), findsNWidgets(2));
    expect(find.text('Путевая точка'), findsNothing);
  });
}
