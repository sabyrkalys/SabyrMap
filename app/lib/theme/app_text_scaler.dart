import 'package:flutter/painting.dart';

/// Enlarges the app text while retaining the device accessibility scaling.
class AppTextScaler extends TextScaler {
  const AppTextScaler(this.systemScaler);

  static const double factor = 1.2;
  final TextScaler systemScaler;

  @override
  double scale(double fontSize) => systemScaler.scale(fontSize) * factor;

  @override
  @Deprecated('Use scale instead')
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) => other is AppTextScaler && other.systemScaler == systemScaler;

  @override
  int get hashCode => systemScaler.hashCode;
}
