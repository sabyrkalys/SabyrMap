import 'dart:async';

import 'package:app/explorer/ldk/ldk_editor.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/shape_style.dart';
import 'package:app/landmarks/serialization/landmark_codec.dart';
import 'package:app/landmarks/validation/validation_result.dart';
import 'package:app/map/drawing/shape_dialogs.dart';
import 'package:app/waypoints/waypoint_dialog/waypoint_data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture.dart';

void main() {
  late ServicesFixture fixture;
  setUp(() async => fixture = await ServicesFixture.create());
  tearDown(() => fixture.dispose());
  const a = LandmarkLocation(latitude: 48, longitude: 37);
  const b = LandmarkLocation(latitude: 48.01, longitude: 37);
  const c = LandmarkLocation(latitude: 48, longitude: 37.01);
  const d = LandmarkLocation(latitude: 48.01, longitude: 37.01);

  test('concurrent contour saves share one write and a failed save can be retried', () async {
    final mode = fixture.services.editMode;
    final pending = Completer<void>();
    var calls = 0;
    mode.editObject(
      const AreaObject(
        polygons: [
          AreaPolygon(outline: [a, b, c]),
        ],
      ),
      path: 'collection.ldk::0',
      save: (_) async {
        calls++;
        if (calls == 1) await pending.future;
      },
    );
    mode.addPoint(d);
    final draft = mode.state.target;
    final first = mode.saveAndClose();
    expect(mode.saveAndClose(), same(first));
    expect(mode.isSaving, isTrue);
    expect(calls, 1);
    final failed = expectLater(first, throwsStateError);
    pending.completeError(StateError('Test write failure'));
    await failed;
    expect(mode.isSaving, isFalse);
    expect(mode.state.target, same(draft));
    await mode.saveAndClose();
    expect(calls, 2);
    expect(mode.state.target, isNull);
    expect(mode.isSaving, isFalse);
  });

  test('circle parameters round-trip with style, alpha, comment and unrelated metadata', () async {
    final old = CircleObject(
      center: a,
      radiusMeters: 50,
      userMetadata: const LandmarkMetadata(entries: {'name': 'Круг 1', 'user_value': 'keep'}),
    );
    final path = await fixture.services.repository.save(LandmarkFile.of(old));
    final source = await fixture.services.repository.load(path);
    final changed = applyShapeProperties(
      source.content,
      const WaypointData(
        name: 'Зона',
        radiusMeters: 1250,
        colorValue: 0x806600FF,
        comment: 'Комментарий',
        website: 'https://example.test',
        note: 'Описание',
        shapeStyle: ShapeStyle(fill: ShapeFill.solid),
      ),
      fixture.services.editor,
    );
    await fixture.services.repository.update(path, LandmarkFile.of(changed), expected: source);
    final stored = (await fixture.services.repository.load(path)).content as CircleObject;
    expect(stored.center, a);
    expect(stored.radiusMeters, 1250);
    expect(stored.userMetadata.colorValue, 0x806600FF);
    expect(stored.userMetadata.description, 'Описание');
    expect(stored.userMetadata.comment, 'Комментарий');
    expect(stored.userMetadata.website, 'https://example.test');
    expect(stored.userMetadata.entries['user_value'], 'keep');
    expect(ShapeStyle.fromMetadata(stored.userMetadata).fill, ShapeFill.solid);
    expect(fixture.services.index.byPath(path)!.name, 'Зона');
    expect(LandmarkCodec.decode(LandmarkCodec.encode(LandmarkFile.of(stored))).content, stored);
  });

  test('invalid shape edits are rejected before touching stored geometry', () {
    const circle = CircleObject(center: a, radiusMeters: 50);
    expect(
      () => applyShapeProperties(circle, const WaypointData(radiusMeters: -1), fixture.services.editor),
      throwsA(isA<ValidationException>()),
    );
    expect(circle.radiusMeters, 50);
  });

  test('editing an area inside LDK changes only its contour and keeps other objects and holes', () async {
    const area = AreaObject(
      polygons: [
        AreaPolygon(
          outline: [a, b, c],
          holes: [
            [a, b, c],
          ],
        ),
      ],
      userMetadata: LandmarkMetadata(entries: {'name': 'Область'}),
    );
    const other = TextObject(location: d, text: 'Не менять');
    final path = await fixture.services.repository.save(LandmarkFile.of(const LdkFileObject(objects: [other, area])));
    final source = (await fixture.services.repository.load(path)).content as LdkFileObject;
    final editor = LdkEditor(fixture.services, path, source);
    final mode = fixture.services.editMode;
    mode.editObject(source.objects[1], path: '$path::1', save: (next) => editor.replaceObject(1, next));
    mode.addPoint(d);
    await mode.saveAndClose();
    final stored = (await fixture.services.repository.load(path)).content as LdkFileObject;
    expect(stored.objects, hasLength(2));
    expect(stored.objects[0], other);
    final changed = stored.objects[1] as AreaObject;
    expect(changed.polygons.single.outline, [a, b, c, d]);
    expect(changed.polygons.single.holes, area.polygons.single.holes);
    expect(fixture.services.index.byType(LandmarkType.area), hasLength(1));
    expect(mode.state.target, isNull);
    expect(fixture.services.index.nestedIn(path).length, 2);
  });

  test('cancelling contour edits leaves the original file byte-equivalent', () async {
    const area = AreaObject(
      polygons: [
        AreaPolygon(outline: [a, b, c]),
      ],
    );
    final path = await fixture.services.repository.save(LandmarkFile.of(area));
    final source = await fixture.services.repository.load(path);
    await fixture.services.editMode.open(path, LandmarkType.area);
    fixture.services.editMode.addPoint(d);
    fixture.services.editMode.close();
    expect(await fixture.services.repository.load(path), source);
  });
}
