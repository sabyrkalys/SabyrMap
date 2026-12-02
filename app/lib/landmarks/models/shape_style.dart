import 'landmark_metadata.dart';

enum ShapeFill { outlined, solid }

/// Text styles follow the reference picker order; name styles are anchored at the point.
enum TextPlacement { defaults, location, locationName, centered, right, left }

class ShapeStyle {
  const ShapeStyle({this.fill = ShapeFill.outlined, this.placement = TextPlacement.centered});

  final ShapeFill fill;
  final TextPlacement placement;

  static const fillKey = 'shape_fill';
  static const placementKey = 'text_placement';

  factory ShapeStyle.fromMetadata(LandmarkMetadata metadata) {
    final style = metadata.style;
    return ShapeStyle(
      fill: ShapeFill.values.where((v) => v.name == style?[fillKey]).firstOrNull ?? ShapeFill.outlined,
      placement:
          TextPlacement.values.where((v) => v.name == style?[placementKey]).firstOrNull ?? TextPlacement.centered,
    );
  }

  String encode({Map<String, dynamic>? existing}) =>
      LandmarkMetadata.encodeStyle({...?existing, fillKey: fill.name, placementKey: placement.name});

  bool get showsPoint => placement.index < TextPlacement.centered.index;
  bool get showsName => placement != TextPlacement.location;
  String get anchor => switch (placement) {
    TextPlacement.right => 'left',
    TextPlacement.left => 'right',
    TextPlacement.defaults || TextPlacement.locationName => 'top',
    _ => 'center',
  };

  ShapeStyle copyWith({ShapeFill? fill, TextPlacement? placement}) =>
      ShapeStyle(fill: fill ?? this.fill, placement: placement ?? this.placement);
}
