import 'package:app/theme/app_text_scaler.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('base size grows to 18 while keeping system text scaling', () {
    expect(const AppTextScaler(TextScaler.noScaling).scale(15), closeTo(18, .001));
    expect(const AppTextScaler(TextScaler.linear(1.5)).scale(15), closeTo(27, .001));
  });
}
