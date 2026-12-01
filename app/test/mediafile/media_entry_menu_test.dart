import 'package:app/mediafile/media_entry_menu.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(1024, 640), const Size(640, 1024), const Size(360, 640), const Size(640, 360)]) {
    testWidgets('folder menu adapts and remains scrollable at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMediaEntryMenu(context, name: 'Maps', folder: true, editable: true),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byKey(const Key('media_entry_menu')));
      expect(rect.width, closeTo(size.shortestSide * .85625, .1));
      expect(rect.height, lessThanOrEqualTo(size.height * .92 + .1));
      expect(find.byKey(const Key('media_entry_browse')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('media_entry_delete')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
