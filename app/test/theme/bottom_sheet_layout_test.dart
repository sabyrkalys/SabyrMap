import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [const Size(1024, 640), const Size(800, 360), const Size(640, 1024)]) {
    testWidgets('the app theme never centers a narrow bottom sheet at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => const SizedBox(height: 100, child: Center(child: Text('Панель'))),
                ),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(BottomSheet));
      expect(rect.left, 0);
      expect(rect.width, size.width);
      expect(rect.bottom, size.height);
      expect(tester.takeException(), isNull);
    });
  }
}
