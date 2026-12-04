import 'dart:async';

import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/routing/auto_routing_controller.dart';
import 'package:app/map/routing/routing_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../landmarks/services/fixture.dart';

LandmarkLocation p(int index) => LandmarkLocation(latitude: 52.5 + index * .01, longitude: 13.4);

class FakeEngine implements RoutingEngine {
  final calls = <(List<LandmarkLocation>, RoutingProfile)>[];
  Future<List<RoutingLeg>> Function(List<LandmarkLocation>, RoutingProfile)? handler;
  int cancellations = 0;
  List<RoutingLeg> result(List<LandmarkLocation> anchors) => [
    for (var i = 1; i < anchors.length; i++)
      RoutingLeg(
        locations: [
          anchors[i - 1],
          LandmarkLocation(latitude: anchors[i - 1].latitude, longitude: 13.401),
          anchors[i],
        ],
        distanceMeters: 1200,
        durationSeconds: 240,
      ),
  ];
  @override
  Future<List<RoutingLeg>> route(List<LandmarkLocation> anchors, RoutingProfile profile) async {
    calls.add((anchors, profile));
    return handler == null ? result(anchors) : handler!(anchors, profile);
  }

  @override
  void cancel() {
    cancellations++;
  }
}

void main() {
  late ServicesFixture f;
  late FakeEngine engine;
  late AutoRoutingController controller;
  setUp(() async {
    f = await ServicesFixture.create();
    engine = FakeEngine();
    controller = AutoRoutingController(f.services.editMode, engine, remember: (_) async {});
    controller.start(
      origin: p(0),
      metadata: const LandmarkMetadata(entries: {'name': 'QA routing', 'color': 0xFF123456, 'comment': 'keep'}),
      folder: f.paths.landmarks,
      profile: RoutingProfile.car,
    );
  });
  tearDown(() {
    controller.dispose();
    f.dispose();
  });

  test('legs remain in a draft until save; delete needs no network and metadata survives', () async {
    expect(controller.canSave, isFalse);
    await controller.add(p(1));
    await controller.add(p(2));
    expect(engine.calls, hasLength(2));
    expect(controller.anchors, [p(0), p(1), p(2)]);
    expect(controller.distanceMeters, 2400);
    expect(f.services.index.items, isEmpty);
    controller.removeLast();
    expect(engine.calls, hasLength(2));
    expect(controller.anchors, [p(0), p(1)]);
    final path = await f.services.editMode.saveAndClose();
    final object = (await f.services.repository.load(path!)).content as TrackObject;
    expect(object.segments.single.locations, hasLength(3));
    expect(object.userMetadata.name, 'QA routing');
    expect(object.userMetadata.entries['comment'], 'keep');
    expect(object.userMetadata.entries['routing_profile'], 'car');
    expect(object.userMetadata.entries['routing_duration_s'], 240);
    expect(controller.active, isFalse);
  });

  test('failure keeps the last good geometry; retry appends just once', () async {
    await controller.add(p(1));
    final original = f.services.editMode.state.target!.object;
    engine.handler = (_, _) async => throw const RoutingException(RoutingFailure.noRoute);
    await controller.add(p(2));
    expect(f.services.editMode.state.target!.object, same(original));
    expect(controller.anchors, [p(0), p(1)]);
    expect(controller.error, RoutingFailure.noRoute);
    expect(controller.canSave, isFalse);
    engine.handler = null;
    await controller.retry();
    expect(controller.anchors, [p(0), p(1), p(2)]);
    expect(controller.canSave, isTrue);
  });

  test('pending add ignores repeated presses and can be removed; late result is ignored', () async {
    final pending = Completer<List<RoutingLeg>>();
    engine.handler = (_, _) => pending.future;
    final operation = controller.add(p(1));
    await controller.add(p(2));
    await controller.changeProfile(RoutingProfile.foot);
    expect(engine.calls, hasLength(1));
    expect(controller.busy, isTrue);
    controller.removeLast();
    expect(controller.busy, isFalse);
    expect(controller.anchors, [p(0)]);
    pending.complete(engine.result([p(0), p(1)]));
    await operation;
    expect(controller.anchors, [p(0)]);
    expect((f.services.editMode.state.target!.object as TrackObject).segments.single.locations, [p(0)]);
  });

  test('replacement and a new session cannot be changed by an earlier response', () async {
    final pending = Completer<List<RoutingLeg>>();
    engine.handler = (_, _) => pending.future;
    final operation = controller.add(p(1));
    f.services.editMode.startNew(LandmarkType.area);
    expect(controller.active, isFalse);
    controller.start(
      origin: p(5),
      metadata: const LandmarkMetadata(entries: {'name': 'New'}),
      folder: f.paths.landmarks,
      profile: RoutingProfile.manual,
    );
    pending.complete(engine.result([p(0), p(1)]));
    await operation;
    expect(controller.anchors, [p(5)]);
    expect(controller.profile, RoutingProfile.manual);
  });

  test('changing a profile recalculates all anchors; failed change preserves old profile', () async {
    await controller.add(p(1));
    await controller.add(p(2));
    engine.handler = (_, _) async => throw const RoutingException(RoutingFailure.unavailable);
    await controller.changeProfile(RoutingProfile.bicycle);
    expect(controller.profile, RoutingProfile.car);
    expect(engine.calls.last.$1, [p(0), p(1), p(2)]);
    engine.handler = null;
    await controller.retry();
    expect(controller.profile, RoutingProfile.bicycle);
    expect(controller.durationSeconds, 480);
    controller.removeLast();
    expect(controller.durationSeconds, 240);
    await controller.changeProfile(RoutingProfile.manual);
    expect(controller.durationSeconds, isNull);
    expect(f.services.editMode.state.target!.object.userMetadata.entries.containsKey('routing_duration_s'), isFalse);
    expect(controller.canSave, isTrue);
  });

  test('manual drawing stays offline, ignores duplicate positions and bounds anchor count', () async {
    await controller.changeProfile(RoutingProfile.manual);
    await controller.add(p(0));
    for (var i = 1; i <= 25; i++) {
      await controller.add(p(i));
    }
    expect(controller.anchors, hasLength(25));
    expect(engine.calls, isEmpty);
    expect(controller.error, RoutingFailure.limit);
    expect(controller.canSave, isTrue);
  });

  test('pause for discard confirmation retains a retryable draft', () async {
    final pending = Completer<List<RoutingLeg>>();
    engine.handler = (_, _) => pending.future;
    final operation = controller.add(p(1));
    controller.pause();
    expect(controller.busy, isFalse);
    expect(controller.canRetry, isTrue);
    pending.complete(engine.result([p(0), p(1)]));
    await operation;
    expect(controller.anchors, [p(0)]);
    engine.handler = null;
    await controller.retry();
    expect(controller.anchors, [p(0), p(1)]);
  });

  test('profile preference persists and unknown values default to car', () async {
    await (await SharedPreferences.getInstance()).setString('routing.profile', 'unknown');
    expect(await RoutingDefaultsStore.load(), RoutingProfile.car);
    await RoutingDefaultsStore.save(RoutingProfile.foot);
    expect(await RoutingDefaultsStore.load(), RoutingProfile.foot);
  });
}
