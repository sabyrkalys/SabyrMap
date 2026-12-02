import 'package:app/map/crosshair_menu.dart';
import 'package:app/map/target_menu_positioner.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('long press menu keeps crosshair and target unobstructed at typical sizes', () {
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(1024, 640)]) {
      for (final target in [
        const Offset(50, 50),
        Offset(size.width - 50, size.height - 50),
        size.center(Offset.zero),
      ]) {
        for (final press in [const Offset(20, 20), Offset(size.width - 20, size.height - 20)]) {
          final rect = longPressMenuBounds(size, EdgeInsets.zero, press, target: target);
          expect(rect.contains(size.center(Offset.zero)), isFalse);
          expect(rect.contains(target), isFalse);
          expect(rect.contains(press), isFalse);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
        }
      }
    }
  });

  Future<Offset> showMenu(WidgetTester tester, Offset? target) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              key: const Key('map_area'),
              width: 400,
              height: 500,
              child: TargetMenuPositioner(
                target: target,
                builder: (context, alignment, triangleOnTop) => CrosshairMenu(
                  hasTarget: true,
                  triangleAlignment: alignment,
                  triangleOnTop: triangleOnTop,
                  onSetTarget: () {},
                  onRemoveTarget: () {},
                  onNewWaypoint: () {},
                  onTargetWaypoint: () {},
                  onInfo: () {},
                  onTools: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getTopLeft(find.byKey(const Key('map_area')));
  }

  testWidgets('uses the map viewport center when the map occupies only part of the display', (tester) async {
    final origin = await showMenu(tester, null);
    final arrow = tester.getRect(find.byKey(const Key('crosshair_menu_triangle')));
    expect(arrow.center.dx, closeTo(origin.dx + 200, 0.5));
    expect(arrow.bottom, closeTo(origin.dy + 250 - 10, 0.5));
  });

  testWidgets('places the target actions clear of the crosshair', (tester) async {
    const target = Offset(315, 320);
    final origin = await showMenu(tester, target);
    final arrow = find.byKey(const Key('crosshair_menu_triangle'));
    final menu = find.byKey(const Key('crosshair_menu'));
    expect(tester.getCenter(arrow).dx, closeTo(origin.dx + target.dx, 0.5));
    expect(tester.getTopLeft(arrow).dy, closeTo(origin.dy + target.dy + 10, 0.5));
    expect(tester.getTopLeft(menu).dy, greaterThan(origin.dy + target.dy));
    expect(tester.getRect(menu).contains(origin + const Offset(200, 250)), isFalse);
    expect(find.text('Убрать цель'), findsOneWidget);
  });

  testWidgets('keeps actions on screen near the right edge', (tester) async {
    const target = Offset(390, 320);
    final origin = await showMenu(tester, target);
    final menu = find.byKey(const Key('crosshair_menu'));
    final arrow = find.byKey(const Key('crosshair_menu_triangle'));
    expect(tester.getTopRight(menu).dx, lessThanOrEqualTo(origin.dx + 400 * .975));
    expect(tester.getCenter(arrow).dx, closeTo(origin.dx + target.dx, 15));
    expect(tester.getTopLeft(arrow).dy, closeTo(origin.dy + target.dy + 10, 0.5));
  });

  testWidgets('places the card below a target at the top edge', (tester) async {
    const target = Offset(180, 40);
    final origin = await showMenu(tester, target);
    final arrow = find.byKey(const Key('crosshair_menu_triangle'));
    final menu = find.byKey(const Key('crosshair_menu'));
    expect(tester.getTopLeft(arrow).dy, closeTo(origin.dy + target.dy + 10, 0.5));
    expect(tester.getTopLeft(menu).dy, greaterThan(tester.getBottomLeft(arrow).dy - 0.5));
    expect(find.text('Убрать цель'), findsOneWidget);
  });
  testWidgets('target actions do not cover the central crosshair', (tester) async {
    for (final target in [const Offset(200, 320), const Offset(200, 180)]) {
      final origin = await showMenu(tester, target);
      final menu = tester.getRect(find.byKey(const Key('crosshair_menu')));
      final arrow = tester.getRect(find.byKey(const Key('crosshair_menu_triangle')));
      final crosshair = origin + const Offset(200, 250);
      expect(menu.contains(crosshair), isFalse);
      expect(arrow.contains(crosshair), isFalse);
      expect(menu.contains(origin + target), isFalse);
    }
  });
}
