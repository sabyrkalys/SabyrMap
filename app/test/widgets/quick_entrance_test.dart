import 'package:app/widgets/quick_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('entrance completes quickly and respects reduced motion', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: QuickEntrance(child: Text('panel'))));
    double opacity() =>
        tester.widget<Opacity>(find.ancestor(of: find.text('panel'), matching: find.byType(Opacity)).first).opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 70));
    expect(opacity(), inExclusiveRange(0.0, 1.0));
    await tester.pump(const Duration(milliseconds: 70));
    expect(opacity(), 1);

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: QuickEntrance(key: ValueKey('reduced'), child: Text('panel')),
        ),
      ),
    );
    await tester.pump();
    expect(opacity(), 1);
  });
}
