import 'package:app/map/crosshair_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tools = [
    'Поиск на карте (по имени)',
    'Спроектировать местоположение',
    'Автомаршрутизация',
    'Измерение',
    'Уклон',
    'Оповещение о сближении',
    'Поделиться',
  ];

  Future<List<String>> pump(WidgetTester tester, {bool hasTarget = false, Widget? landmarkShortcut}) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CrosshairMenu(
              hasTarget: hasTarget,
              landmarkShortcut: landmarkShortcut,
              onSetTarget: () => calls.add('set'),
              onRemoveTarget: () => calls.add('remove'),
              onNewWaypoint: () => calls.add('new'),
              onTargetWaypoint: () => calls.add('waypoint'),
              onInfo: () => calls.add('info'),
            ),
          ),
        ),
      ),
    );
    return calls;
  }

  double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

  testWidgets('shortcuts sit beside the marker and tools actions', (tester) async {
    await pump(tester);

    final pin = find.byKey(const Key('crosshair_menu_pin'));
    expect(pin, findsOneWidget);
    expect(find.byKey(const Key('crosshair_menu_camera')), findsOneWidget);
    expect(find.byKey(const Key('crosshair_menu_info')), findsOneWidget);
    expect(find.byKey(const Key('crosshair_menu_share')), findsOneWidget);
    final marker = find.text('Новая метка...');
    final tools = find.text('Инструменты...');
    expect(top(tester, find.text('Задать цель')), lessThan(top(tester, marker)));
    expect(top(tester, marker), lessThan(top(tester, tools)));
    expect(tester.getCenter(pin).dy, closeTo(tester.getCenter(marker).dy, 0.5));
    expect(tester.getCenter(pin).dx, greaterThan(tester.getTopRight(marker).dx));
    expect(tester.getCenter(find.byKey(const Key('crosshair_menu_info'))).dy, closeTo(tester.getCenter(tools).dy, 0.5));
  });

  testWidgets('pin, camera and share are disabled placeholders', (tester) async {
    await pump(tester);
    for (final key in ['crosshair_menu_pin', 'crosshair_menu_camera', 'crosshair_menu_share']) {
      expect(tester.widget<IconButton>(find.byKey(Key(key))).onPressed, isNull, reason: key);
    }
  });

  testWidgets('items call their callbacks', (tester) async {
    final calls = await pump(tester);
    await tester.tap(find.text('Задать цель'));
    await tester.tap(find.text('Новая метка...'));
    expect(calls, ['set', 'new']);
  });

  testWidgets('with a target the card has only «Убрать цель» and «Путевая точка»', (tester) async {
    final calls = await pump(tester, hasTarget: true);
    expect(find.text('Задать цель'), findsNothing);
    expect(find.text('Новая метка...'), findsNothing);
    expect(find.text('Инструменты...'), findsNothing);
    expect(find.byKey(const Key('crosshair_menu_info')), findsNothing);
    expect(top(tester, find.text('Убрать цель')), lessThan(top(tester, find.text('Путевая точка'))));
    await tester.tap(find.text('Убрать цель'));
    await tester.tap(find.text('Путевая точка'));
    expect(calls, ['remove', 'waypoint']);
  });

  testWidgets('a landmark under the crosshair remains accessible with an active target', (tester) async {
    var opened = false;
    await pump(
      tester,
      hasTarget: true,
      landmarkShortcut: ListTile(title: const Text('Метка у прицела'), onTap: () => opened = true),
    );
    expect(find.text('Убрать цель'), findsOneWidget);
    expect(find.text('Метка у прицела'), findsOneWidget);
    await tester.tap(find.text('Метка у прицела'));
    expect(opened, isTrue);
  });

  testWidgets('«Инструменты...» shows the tools list and back returns', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();

    for (final tool in tools) {
      expect(find.text(tool), findsOneWidget, reason: tool);
    }
    expect(find.text('Задать цель'), findsNothing);

    await tester.tap(find.byKey(const Key('crosshair_menu_tools_back')));
    await tester.pumpAndSettle();
    expect(find.text('Задать цель'), findsOneWidget);
    expect(find.text(tools.first), findsNothing);
  });

  testWidgets('triangle sits under the card, horizontally centred', (tester) async {
    await pump(tester);
    final card = find.byKey(const Key('crosshair_menu'));
    final triangle = find.byKey(const Key('crosshair_menu_triangle'));
    final rowHeight = CrosshairMenu.rowHeightOf(tester.element(card));
    expect(tester.getSize(triangle).height, closeTo(rowHeight * .35, 0.01));
    expect(tester.getTopLeft(triangle).dy, tester.getBottomLeft(card).dy);
    expect(tester.getCenter(triangle).dx, tester.getCenter(card).dx);
    expect(tester.getSize(card).height, closeTo(3 * rowHeight, 0.01));
  });

  testWidgets('info icon is active and calls back', (tester) async {
    final calls = await pump(tester);
    expect(tester.widget<IconButton>(find.byKey(const Key('crosshair_menu_info'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('crosshair_menu_info')));
    expect(calls, ['info']);
  });
}
