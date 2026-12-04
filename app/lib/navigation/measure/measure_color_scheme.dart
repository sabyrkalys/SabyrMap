/// Measurement: red at north, white at east/west, blue at south.
abstract final class MeasureColorScheme {
  static const int red = 0xFFFF0000;
  static const int white = 0xFFFFFFFF;
  static const int blue = 0xFF0000FF;

  /// Цвет ARGB для азимута в градусах (любой, приводится к [0, 360)).
  static int colorFor(double azimuthDeg) {
    final a = azimuthDeg % 360;
    // Отклонение от севера, 0..180.
    final fromNorth = a > 180 ? 360 - a : a;
    return fromNorth <= 90 ? _mix(red, white, fromNorth / 90) : _mix(white, blue, (fromNorth - 90) / 90);
  }

  static int _mix(int from, int to, double t) {
    int channel(int shift) {
      final a = (from >> shift) & 0xFF;
      final b = (to >> shift) & 0xFF;
      return (a + (b - a) * t).round() & 0xFF;
    }

    return 0xFF000000 | channel(16) << 16 | channel(8) << 8 | channel(0);
  }
}
