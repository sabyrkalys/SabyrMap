import 'package:app/navigation/measure/measure_controller.dart';
import 'package:app/navigation/measure/measurement_object.dart';
import 'dart:typed_data';

import 'package:app/landmarks/map_data/landmark_features.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/shape_style.dart';
import 'package:app/map/landmark_layer.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/waypoints/waypoint_types.dart';
import 'package:flutter_test/flutter_test.dart';

LandmarkLocation _loc(double lat, double lon) => LandmarkLocation(latitude: lat, longitude: lon);

Map<String, dynamic> _props(Map<String, dynamic> feature) => feature['properties'] as Map<String, dynamic>;

void main() {
  test('measurement labels keep their segment colour and WGS84 distance with readable casing', () {
    final controller = MeasureController();
    addTearDown(controller.dispose);
    controller.addPoint(_loc(0, 0));
    controller.addPoint(_loc(1, 0));
    final features = LandmarkFeatures.of('/measure.trk', controller.state.toTrackObject());
    final prepared = LandmarkLayer.prepare(features, (_, _) => null);
    final line = prepared.features.singleWhere((f) => _props(f)['role'] == 'line');
    final label = prepared.features.singleWhere((f) => _props(f)['role'] == 'label');
    expect(_props(label)['paint_color'], _props(line)['paint_color']);
    final direction = prepared.features.singleWhere((f) => _props(f)['role'] == 'measurementArrow');
    expect(_props(direction)['measurement_arrow'], 'landmarks-measurement-arrow-FF0000');
    expect((direction['geometry'] as Map)['coordinates'], [0.0, .75]);
    expect((label['geometry'] as Map)['coordinates'], [0.0, .5]);
    expect(_props(direction)['paint_color'], _props(line)['paint_color']);
    expect(_props(direction)['text'], isNull);
    expect(_props(label)['measurement_arrow'], isNull);
    expect(_props(label)['text'], '110,57\u202fкм\n0.0°');
    final style = LandmarkLayer.styleProperties(MarkerSize.medium)[LandmarkLayer.measurementLabelLayerId]!.toJson();
    expect(style['text-color'], '#FFFFFF');
    expect(style['text-halo-color'], '#212121');
    expect(style['text-anchor'], 'center');
    expect(style['text-offset'], [0, 0]);
    expect(style['icon-image'], isNull);
    final arrow = LandmarkLayer.styleProperties(MarkerSize.medium)[LandmarkLayer.measurementArrowLayerId]!.toJson();
    expect(arrow['icon-image'], ['get', 'measurement_arrow']);
    expect(arrow['icon-rotate'], ['get', 'measurement_bearing']);
    expect(arrow['icon-rotation-alignment'], 'map');
    expect(arrow['icon-allow-overlap'], true);
    expect(arrow['text-field'], isNull);
    expect(LandmarkLayer.layerIds.indexOf(LandmarkLayer.measurementArrowLayerId),
        greaterThan(LandmarkLayer.layerIds.indexOf(LandmarkLayer.measurementLabelLayerId)));
  });

  test('default text names follow the names switch; explicit names and location points remain', () {
    final features = [
      for (final placement in TextPlacement.values)
        ...LandmarkFeatures.of(
          '/${placement.name}.lbl',
          TextObject(
            location: _loc(1, 2),
            text: placement.name,
            userMetadata: LandmarkMetadata(entries: {'style': ShapeStyle(placement: placement).encode()}),
          ),
        ),
    ];
    for (final enabled in [false, true, false]) {
      final result = LandmarkLayer.prepare(features, (_, _) => null, showNames: enabled);
      final names = result.features.where((f) => _props(f)['role'] == 'label').map((f) => _props(f)['text']);
      expect(
        names,
        enabled
            ? ['defaults', 'locationName', 'centered', 'right', 'left']
            : ['locationName', 'centered', 'right', 'left'],
      );
      expect(result.features.where((f) => _props(f)['role'] == 'point').length, 3);
      expect(result.paths.length, result.features.length);
    }
  });
  test('the configured color and opacity apply to unstyled points, fills and lines', () {
    (String, double) style(String role, {String? kind, String? color}) =>
        LandmarkLayer.paintStyle({'role': role, 'kind': kind, 'color': color}, 0x8042AD1B);
    for (final role in ['point', 'line', 'fill']) {
      expect(style(role), ('#42AD1B', 128 / 255));
      expect(style(role, color: '#123456'), ('#123456', 1.0));
    }
    expect(style('point', kind: defaultWaypointType), ('#42AD1B', 128 / 255));
    expect(style('point', kind: 'nonsense'), ('#42AD1B', 128 / 255));
    expect(style('point', kind: 'danger'), (waypointTypeColors['danger'], 1.0));
    expect(style('label'), (LandmarkLayer.defaultLabelColor, 1.0));
  });

  test('recording bounds and statistics are independently filtered without hiding track waypoints', () {
    LandmarkLocation sample(double lon, int seconds, int elevation) => LandmarkLocation(
      latitude: 48,
      longitude: lon,
      values: [
        LocationValue(type: LocationValueType.utcTime, value: seconds * 1000),
        LocationValue(type: LocationValueType.elevation, value: elevation * 1000),
      ],
    );
    final track = TrackObject(
      segments: [
        const TrackSegment(),
        TrackSegment(locations: [sample(0, 1, 200), sample(0, 91, 200), sample(.001, 151, 250)]),
        TrackSegment(locations: [sample(.05, 500, 180), sample(.051, 510, 230)]),
        const TrackSegment(),
      ],
      waypoints: [WaypointObject(location: _loc(48, .03))],
    );
    final features = LandmarkFeatures.of('/m/t.trk', track);
    final bounds = features.map(_props).where((p) => p['role'] == 'trackTime');
    expect(bounds.map((p) => p['time']), [1000, 510000]);
    final events = {
      for (final f in features.where((f) => _props(f)['role'] == 'trackEvent'))
        _props(f)['event']: (_props(f)['value'], (f['geometry'] as Map)['coordinates']),
    };
    expect(events, hasLength(4));
    expect(events['pause']!.$1, 90000);
    expect(events['pause']!.$2, [0.0, 48.0]);
    expect(events['minimumElevation']!.$1, 180.0);
    expect(events['minimumElevation']!.$2, [.05, 48.0]);
    expect(events['maximumElevation']!.$1, 250.0);
    expect(events['maximumElevation']!.$2, [.001, 48.0]);
    expect((events['maximumSpeed']!.$2 as List).first, .051);

    List<Object?> roles({required bool bounds, required bool events}) => LandmarkLayer.prepare(
      features,
      (_, _) => null,
      trackTimeBounds: bounds,
      trackEvents: events,
    ).features.map((f) => _props(f)['role']).toList();

    expect(roles(bounds: false, events: false), ['line', 'line', 'point']);
    expect(roles(bounds: true, events: false), ['line', 'line', 'point', 'trackTime', 'trackTime']);
    expect(roles(bounds: false, events: true), [
      'line',
      'line',
      'point',
      'trackEvent',
      'trackEvent',
      'trackEvent',
      'trackEvent',
    ]);
  });

  group('prepare', () {
    final route = RouteObject(
      userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: 'Тропа'}),
      waypoints: [
        WaypointObject(userMetadata: LandmarkMetadata(), location: _loc(42.0, 74.0)),
        WaypointObject(userMetadata: LandmarkMetadata(), location: _loc(42.1, 74.1)),
      ],
    );

    test('every object gets a numeric id that leads back to its landmark path', () {
      final features = [
        ...LandmarkFeatures.of('/m/a.rte', route),
        ...LandmarkFeatures.of('/m/b.wpt', WaypointObject(userMetadata: LandmarkMetadata(), location: _loc(1, 2))),
      ];
      final prepared = LandmarkLayer.prepare(features, (_, _) => null);

      expect([for (final f in prepared.features) f['id']], ['0', '1', '2', '3']);
      expect(prepared.paths, ['/m/a.rte', '/m/a.rte', '/m/a.rte', '/m/b.wpt']);
      expect([for (final f in prepared.features) _props(f)['paint_color']], everyElement(isA<String>()));
    });

    test('only a point with its own icon gets an icon image', () {
      final metadata = LandmarkMetadata(entries: {LandmarkMetadata.userIconKey: 'camp.png'});
      final features = [
        ...LandmarkFeatures.of('/m/p.wpt', WaypointObject(userMetadata: metadata, location: _loc(1, 2))),
        ...LandmarkFeatures.of('/m/q.wpt', WaypointObject(userMetadata: LandmarkMetadata(), location: _loc(1, 2))),
        ...LandmarkFeatures.of('/m/c.cir', CircleObject(userMetadata: metadata, center: _loc(1, 2), radiusMeters: 50)),
      ];
      final asked = <String>[];
      final prepared = LandmarkLayer.prepare(features, (file, color) {
        asked.add('$file $color');
        return 'img-$file';
      });

      expect(_props(prepared.features[0])['icon_image'], 'img-camp.png');
      expect(_props(prepared.features[1]).containsKey('icon_image'), isFalse);
      expect(_props(prepared.features[2]).containsKey('icon_image'), isFalse);
      expect(asked, ['camp.png #9145E7']);
    });

    test('media points get the built-in camera or microphone unless they have a custom icon', () {
      WaypointObject point({bool photo = false, bool audio = false, String? icon}) => WaypointObject(
        location: _loc(1, 2),
        userMetadata: LandmarkMetadata(
          entries: {
            if (photo) LandmarkMetadata.waypointPhotoKey: Uint8List.fromList([1]),
            if (audio) LandmarkMetadata.waypointAudioKey: Uint8List.fromList([2]),
            LandmarkMetadata.userIconKey: ?icon,
          },
        ),
      );
      final features = [
        ...LandmarkFeatures.of('/plain.wpt', point()),
        ...LandmarkFeatures.of('/photo.wpt', point(photo: true)),
        ...LandmarkFeatures.of('/custom.wpt', point(photo: true, icon: 'camp.png')),
        ...LandmarkFeatures.of('/missing.wpt', point(photo: true, icon: 'missing.png')),
        ...LandmarkFeatures.of('/audio.wpt', point(audio: true)),
        ...LandmarkFeatures.of('/both.wpt', point(photo: true, audio: true)),
        ...LandmarkFeatures.of('/custom-audio.wpt', point(audio: true, icon: 'camp.png')),
      ];
      final result = LandmarkLayer.prepare(
        features,
        (name, _) => name == 'camp.png' ? 'camp' : null,
        photoIconImage: 'camera',
        audioIconImage: 'microphone',
      );
      expect(
        [for (final feature in result.features) _props(feature)['icon_image']],
        [null, 'camera', 'camp', 'camera', 'microphone', 'camera', 'camp'],
      );
      expect(result.features[1]['properties'], containsPair('waypoint_photo', true));
      expect(result.features[1]['properties'], isNot(contains(LandmarkMetadata.waypointPhotoKey)));
      expect(result.features[4]['properties'], containsPair('waypoint_audio', true));
      expect(result.features[4]['properties'], isNot(contains(LandmarkMetadata.waypointAudioKey)));
    });

    test('photo points default to black and pass their custom or category color to photoIconImageForColor', () {
      WaypointObject photoPoint({int? color, String? kind}) => WaypointObject(
        location: _loc(1, 2),
        userMetadata: LandmarkMetadata(
          entries: {
            LandmarkMetadata.waypointPhotoKey: Uint8List.fromList([1]),
            LandmarkMetadata.colorKey: ?color,
            LandmarkMetadata.kindKey: ?kind,
          },
        ),
      );
      final features = [
        ...LandmarkFeatures.of('/default.wpt', photoPoint()),
        ...LandmarkFeatures.of('/custom.wpt', photoPoint(color: 0xFFFF0000)),
        ...LandmarkFeatures.of('/water.wpt', photoPoint(kind: 'water')),
      ];
      final result = LandmarkLayer.prepare(
        features,
        (_, _) => null,
        photoIconImageForColor: (color) => 'camera-$color',
      );
      expect(
        result.features.map((f) => _props(f)['paint_color']),
        ['#000000', '#FF0000', '#2196F3'],
      );
      expect(
        result.features.map((f) => _props(f)['icon_image']),
        ['camera-#000000', 'camera-#FF0000', 'camera-#2196F3'],
      );
    });

    test('a track segment with its own color keeps it when the default changes', () {
      final track = TrackObject(
        segments: [
          TrackSegment(locations: [_loc(1, 2), _loc(2, 3)]),
          TrackSegment(
            locations: [_loc(3, 4), _loc(4, 5)],
            userMetadata: const LandmarkMetadata(entries: {LandmarkMetadata.colorKey: 0xFFDC1800}),
          ),
        ],
      );
      final prepared = LandmarkLayer.prepare(
        LandmarkFeatures.of('/m/track.trk', track),
        (_, _) => null,
        markerColorArgb: 0x802BAA11,
      );
      expect(prepared.features.map((f) => _props(f)['paint_color']), ['#2BAA11', '#DC1800']);
      expect(prepared.features.map((f) => _props(f)['paint_opacity']), [128 / 255, 1]);
    });

    test('a missing icon file leaves the point a plain dot', () {
      final metadata = LandmarkMetadata(entries: {LandmarkMetadata.userIconKey: 'gone.png'});
      final prepared = LandmarkLayer.prepare(
        LandmarkFeatures.of('/m/p.wpt', WaypointObject(userMetadata: metadata, location: _loc(1, 2))),
        (_, _) => null,
      );
      expect(_props(prepared.features.single).containsKey('icon_image'), isFalse);
    });
  });

  test('marker presets resize points, icons and lines together without shrinking the touch area', () {
    Map<String, dynamic> properties(MarkerSize size, String layer) =>
        LandmarkLayer.styleProperties(size)[layer]!.toJson();
    final baseline = properties(MarkerSize.medium, LandmarkLayer.lineLayerId);
    expect(baseline['line-width'], 3);
    for (final (index, size) in MarkerSize.values.indexed) {
      final scale = LandmarkLayer.sizeScale(size);
      if (index > 0) expect(scale, greaterThan(LandmarkLayer.sizeScale(MarkerSize.values[index - 1])));
      final line = properties(size, LandmarkLayer.lineLayerId);
      expect(line['line-width'], 3 * scale);
      expect(line['line-color'], baseline['line-color']);
      expect(line['line-cap'], 'round');
      final dot = properties(size, LandmarkLayer.dotLayerId);
      expect((dot['circle-radius'] as List).last, 4.5 * scale);
      expect(dot['circle-stroke-width'], 0.5 * scale);
      final icon = properties(size, LandmarkLayer.iconLayerId);
      expect(icon['icon-size'], scale);
      expect(icon['icon-allow-overlap'], isTrue);
      final label = properties(size, LandmarkLayer.labelLayerId);
      expect((label['text-size'] as List).last, scale);
      expect(label['text-field'], ['get', 'text']);
      expect(properties(size, LandmarkLayer.hitLayerId)['circle-radius'], greaterThanOrEqualTo(12));
    }
  });

  test('landmark outlines and shadows control separate layers and preserve the map geometry', () {
    for (final outlines in [false, true]) {
      for (final shadows in [false, true]) {
        final style = LandmarkLayer.styleProperties(MarkerSize.medium, outlines: outlines, shadows: shadows);
        Map<String, dynamic> paint(String layer) => style[layer]!.toJson();

        expect(paint(LandmarkLayer.lineOutlineLayerId)['line-opacity'], outlines ? isA<List>() : 0);
        expect(paint(LandmarkLayer.dotLayerId)['circle-stroke-width'], outlines ? 0.5 : 0);
        expect(paint(LandmarkLayer.trackTimeDotLayerId)['circle-stroke-width'], outlines ? 1.25 : 0);
        expect(paint(LandmarkLayer.lineShadowLayerId)['line-opacity'], shadows ? isA<List>() : 0);
        expect(paint(LandmarkLayer.haloLayerId)['circle-opacity'], shadows ? isA<List>() : 0);
        expect(paint(LandmarkLayer.trackEventShadowLayerId)['circle-opacity'], shadows ? isA<List>() : 0);
        expect(paint(LandmarkLayer.lineLayerId)['line-width'], 3);
        expect(paint(LandmarkLayer.outlineLayerId)['line-width'], 2);
        expect(paint(LandmarkLayer.labelLayerId)['text-halo-width'], 1.5);
      }
    }
    expect(LandmarkLayer.tappableLayerIds, isNot(contains(LandmarkLayer.lineOutlineLayerId)));
    expect(LandmarkLayer.tappableLayerIds, isNot(contains(LandmarkLayer.lineShadowLayerId)));
  });

  test('a tap on the larger invisible circle under a point finds the point', () {
    expect(LandmarkLayer.tappableLayerIds, contains(LandmarkLayer.hitLayerId));
    expect(LandmarkLayer.layerIds, contains(LandmarkLayer.hitLayerId));
  });
}
