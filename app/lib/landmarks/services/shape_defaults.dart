import 'package:shared_preferences/shared_preferences.dart';

import '../models/landmark_metadata.dart';
import '../models/shape_style.dart';

class ShapeDefaults {
  const ShapeDefaults({this.radiusMeters = 50, this.kilometres = false, this.style = const ShapeStyle()});

  final double radiusMeters;
  final bool kilometres;
  final ShapeStyle style;
}

/// Remembers confirmed shape choices locally; invalid saved values fall back to defaults.
abstract final class ShapeDefaultsStore {
  static Future<ShapeDefaults> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final radius = prefs.getDouble('shape.radius_m');
      final style = prefs.getString('shape.style');
      return ShapeDefaults(
        radiusMeters: radius != null && radius.isFinite && radius > 0 && radius <= 20000000 ? radius : 50,
        kilometres: prefs.getBool('shape.kilometres') ?? false,
        style: style == null
            ? const ShapeStyle()
            : ShapeStyle.fromMetadata(LandmarkMetadata(entries: {LandmarkMetadata.styleKey: style})),
      );
    } on Exception {
      return const ShapeDefaults();
    }
  }

  static Future<void> save(ShapeDefaults values) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('shape.radius_m', values.radiusMeters);
      await prefs.setBool('shape.kilometres', values.kilometres);
      await prefs.setString('shape.style', values.style.encode());
    } on Exception {
      // Saving a preference must not prevent saving the landmark itself.
    }
  }
}
