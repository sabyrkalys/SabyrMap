import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/landmarks/map_data/landmark_features.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/landmark_layer.dart';
import 'package:app/navigation/measure/measure_controller.dart';
import 'package:app/navigation/measure/measure_segment.dart';
import 'package:app/navigation/measure/measure_state.dart';
import 'package:app/navigation/measure/measurement_object.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';

const a = LandmarkLocation(latitude: 10.5, longitude: 10.5);
const b = LandmarkLocation(latitude: 10.51, longitude: 10.5);

void main() {
  test('slope uses rise over horizontal geodesic distance; zero is a known height', () async {
    final controller = MeasureController();
    addTearDown(controller.dispose);
    await controller.start(MeasureMode.slope, withElevation(a, 0), name: 'Slope');
    await controller.addPosition(withElevation(b, 100));
    final segment = controller.state.segments.single;
    expect(segment.distanceMeters, closeTo(1111.9508, .001));
    expect(segment.riseMeters, 100);
    expect(segment.slopePercent, closeTo(8.9932, .0001));
    controller.setElevation(1, -100);
    expect(controller.state.segments.single.slopePercent, lessThan(0));
    controller.setElevation(1, null);
    expect(controller.state.segments.single.slopePercent, isNull);
    expect(controller.state.manualHeights, isEmpty);
  });

  test('missing or failed elevation stays unknown, not flat', () async {
    final controller = MeasureController(elevationAt: (_) async => throw const FileSystemException('missing'));
    addTearDown(controller.dispose);
    await controller.start(MeasureMode.slope, a, name: 'Slope');
    await controller.addPosition(b);
    expect(controller.state.segments.single.riseMeters, isNull);
    expect(controller.state.segments.single.slopePercent, isNull);
    controller.setElevation(0, 0);
    controller.setElevation(1, 0);
    expect(controller.state.segments.single.slopePercent, 0);
    expect(controller.state.manualHeights, {0, 1});
  });

  test('late DEM reads cannot restore a closed or replaced measurement', () async {
    final pending = Completer<double?>();
    final controller = MeasureController(elevationAt: (_) => pending.future);
    addTearDown(controller.dispose);
    final operation = controller.start(MeasureMode.slope, a, name: 'Old');
    expect(controller.state.busy, isTrue);
    await controller.addPosition(b);
    controller.close();
    await controller.start(MeasureMode.distance, b, name: 'New');
    pending.complete(42);
    await operation;
    expect(controller.state.name, 'New');
    expect(controller.state.points, [b]);
    expect(controller.state.busy, isFalse);
  });

  test('disposed measurement ignores pending elevation without notifying', () async {
    final pending = Completer<double?>();
    final controller = MeasureController(elevationAt: (_) => pending.future);
    final operation = controller.start(MeasureMode.slope, a, name: 'Disposed');
    controller.dispose();
    pending.complete(12);
    await operation;
  });

  test('remove during a lookup cancels the pending point and keeps committed ones', () async {
    final pending = Completer<double?>();
    final controller = MeasureController(elevationAt: (_) => pending.future);
    addTearDown(controller.dispose);
    await controller.start(MeasureMode.slope, withElevation(a, 0), name: 'Slope');
    final operation = controller.addPosition(b);
    controller.removeLast();
    pending.complete(100);
    await operation;
    expect(controller.state.points, [withElevation(a, 0)]);
    expect(controller.state.busy, isFalse);
  });

  test('save coalesces writes, blocks edits and retains the draft on error', () async {
    final controller = MeasureController();
    addTearDown(controller.dispose);
    await controller.start(MeasureMode.distance, a, name: 'Measurement');
    await controller.addPosition(b);
    final pending = Completer<String>();
    var writes = 0;
    Future<String> save(MeasureState snapshot) {
      writes++;
      return pending.future;
    }

    final first = controller.save(save), second = controller.save(save);
    controller.clear();
    controller.removeLast();
    controller.rename('Wrong');
    await controller.start(MeasureMode.distance, a, name: 'Wrong');
    expect(writes, 1);
    expect(controller.state.points, hasLength(2));
    expect(controller.state.name, 'Measurement');
    final check1 = expectLater(first, throwsStateError), check2 = expectLater(second, throwsStateError);
    pending.completeError(StateError('Storage unavailable'));
    await check1;
    await check2;
    expect(controller.state.saving, isFalse);
    expect(controller.state.points, hasLength(2));
    expect(await controller.save((_) async => 'saved.trk'), 'saved.trk');
    expect(controller.state.hasMeasurement, isFalse);
  });

  test('manual height parsing accepts negative decimals and rejects invalid values', () {
    expect(parseMeasurementElevation('-100,25'), -100.25);
    for (final value in ['', 'NaN', 'Infinity', '-12001', '100001', '12 34']) {
      expect(parseMeasurementElevation(value), isNull);
    }
  });

  test('real HGT data feeds slope and survives native serialization with manual provenance', () async {
    final fixture = await ServicesFixture.create();
    addTearDown(fixture.dispose);
    final bytes = ByteData(18);
    final values = [20000, 20000, 20000, 0, 0, 0, -20000, -20000, -20000];
    for (var i = 0; i < values.length; i++) {
      bytes.setInt16(i * 2, values[i]);
    }
    File('${fixture.paths.datastoreDem}/N10E010.hgt').writeAsBytesSync(bytes.buffer.asUint8List());
    final controller = fixture.services.measureController;
    await controller.start(MeasureMode.slope, a, name: 'QA slope');
    await controller.addPosition(b);
    expect(elevationMeters(controller.state.points.first), closeTo(0, .001));
    expect(elevationMeters(controller.state.points.last), closeTo(400, .001));
    expect(controller.state.segments.single.slopePercent, closeTo(35.9728, .001));
    controller.setElevation(1, 500);
    final path = await fixture.services.compositeCreation.createObject(controller.state.toTrackObject());
    final object = (await fixture.services.repository.load(path)).content as TrackObject;
    expect(object.userMetadata.entries['measurement_mode'], 'slope');
    expect(object.userMetadata.entries['measurement_manual_heights'], '[1]');
    expect(elevationMeters(object.segments.single.locations.last), 500);
    final features = LandmarkFeatures.of(path, object);
    final labels = features.where((f) => (f['properties'] as Map)['measurement_mode'] == 'slope').toList();
    expect(labels, hasLength(1));
    expect((labels.single['properties'] as Map)['measurement_slope'], closeTo(44.966, .001));
    final prepared = LandmarkLayer.prepare(
      features,
      (_, _) => null,
      units: const UnitSettings(slope: SlopeUnit.degrees),
      showNames: false,
    );
    final label = prepared.features.singleWhere((f) => (f['properties'] as Map)['measurement_mode'] == 'slope');
    expect((label['properties'] as Map)['text'], endsWith('°'));
  });

  test('measurement and direction heads stay local in both directions across the date line', () async {
    for (final (start, end, bearing, arrowLongitude) in [
      (179.99, -179.99, 90.0, -179.995),
      (-179.99, 179.99, 270.0, 179.995),
    ]) {
      final controller = MeasureController();
      addTearDown(controller.dispose);
      await controller.start(
        MeasureMode.distance,
        LandmarkLocation(latitude: 0, longitude: start),
        name: 'Date line',
      );
      await controller.addPosition(LandmarkLocation(latitude: 0, longitude: end));
      final features = LandmarkFeatures.of('measurement.trk', controller.state.toTrackObject());
      Map props(Map<String, dynamic> feature) => feature['properties'] as Map;
      final line = features.singleWhere((f) => props(f)['role'] == 'line')['geometry'] as Map;
      expect(line['type'], 'MultiLineString');
      final label = features.singleWhere((f) => props(f)['role'] == 'label');
      expect(props(label)['measurement_bearing'], closeTo(bearing, .001));
      expect(props(label)['rotation'], closeTo(0, .001));
      for (final segment in line['coordinates'] as List) {
        expect(((segment.last[0] as num) - (segment.first[0] as num)).abs(), lessThan(1));
      }
      final arrow = features.singleWhere((f) => props(f)['role'] == 'measurementArrow');
      final coordinates = (arrow['geometry'] as Map)['coordinates'] as List;
      expect(coordinates[0], closeTo(arrowLongitude, 1e-9));
      expect(coordinates[1], 0);
      expect(props(arrow)['measurement_bearing'], closeTo(bearing, .001));
      final prepared = LandmarkLayer.prepare(features, (_, _) => null, showNames: false);
      final shownArrow = prepared.features.singleWhere((f) => props(f)['role'] == 'measurementArrow');
      expect(props(shownArrow)['measurement_arrow'], 'landmarks-measurement-arrow-FFFFFF');
      expect(props(shownArrow)['text'], isNull);
      controller.removeLast();
      final remaining = LandmarkFeatures.of('measurement.trk', controller.state.toTrackObject());
      expect(remaining.where((f) => props(f)['role'] == 'measurementArrow'), isEmpty);
      expect(remaining.where((f) => props(f)['role'] == 'line'), isEmpty);
    }
  });
}
