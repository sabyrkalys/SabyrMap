import 'dart:convert';
import 'dart:io';

import 'package:app/app/landmark_services_provider.dart';
import 'package:app/explorer/details/map_landmark_sheet.dart';
import 'package:app/icons/icon_library_scanner.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/map/map_landmark_picker.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/waypoints/waypoint_actions.dart';
import 'package:app/waypoints/waypoint_edits.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as raster;

import '../landmarks/services/fixture.dart';
import '../explorer/landmark_test_helpers.dart' show loc, named, saveObject, wpt;
import 'package:app/landmarks/models/landmark_file.dart';

void main() {
  late ServicesFixture f;
  late String path;

  setUp(() async {
    f = await ServicesFixture.create();
    path = await WaypointEdits(
      f.services,
    ).create(name: 'Summit', type: 'generic', note: '', color: null, lat: 1, lng: 2);
  });
  tearDown(() => f.dispose());

  LandmarkItem item() => f.services.index.byPath(path)!;

  Future<void> pumpButton(WidgetTester tester, void Function(BuildContext context, WidgetRef ref) onPressed) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [landmarkServicesProvider.overrideWithValue(f.services)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Consumer(
            builder: (context, ref, _) =>
                ElevatedButton(onPressed: () => onPressed(context, ref), child: const Text('go')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  /// Даёт записям дойти до индекса, а переходам — отрисовать кадры.
  Future<void> waitFor(WidgetTester tester, bool Function() done, {bool settle = true}) async {
    const interval = Duration(milliseconds: 20);
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(interval));
      await tester.pump(interval);
    }
    if (settle) await tester.pumpAndSettle();
  }

  testWidgets('editing a waypoint writes the name and the picked icon into its file', (tester) async {
    final fs = MemoryFileSystem();
    fs.directory('/base').createSync(recursive: true);
    fs.file('/base/camp.png').createSync();
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base');
    await pumpButton(tester, (context, ref) => editWaypoint(context, ref, item(), iconScanner: scanner));

    expect(tester.widget<TextField>(find.byKey(const Key('waypoint_name_field'))).controller!.text, 'Summit');
    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_tile_camp.png')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Renamed');
    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await waitFor(tester, () => item().name == 'Renamed');

    expect(item().name, 'Renamed');
    expect(item().userIcon, 'camp.png');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('deleting a waypoint removes its file after the confirmation', (tester) async {
    await pumpButton(tester, (context, ref) => deleteWaypoint(context, ref, item()));
    await tester.tap(find.text('Удалить'));
    await waitFor(tester, () => f.services.index.byPath(path) == null);

    expect(File(path).existsSync(), isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  test('a hit on the symbol and label resolves a landmark only once', () {
    const features = [
      {
        'properties': {'path': '/point'},
      },
      {
        'properties': {'path': '/point'},
      },
      {
        'properties': {'path': '/track'},
      },
      {'properties': {}},
    ];
    expect(tappedLandmarkPaths(features), ['/point', '/track']);
  });

  testWidgets('a point tap shows a picker, then slides a full-width card up', (tester) async {
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final point = item();
    await pumpButton(tester, (context, ref) async {
      final picked = await showMapLandmarkPicker(
        context,
        anchor: const Offset(170, 250),
        crosshair: const Offset(400, 300),
        items: [point],
        findParent: (_) => null,
        units: const UnitSettings(),
      );
      if (context.mounted && picked != null) await showMapLandmarkSheet(context, ref, picked.item);
    });

    final picker = find.byKey(const Key('map_landmark_picker'));
    final card = find.byKey(const Key('map_landmark_sheet'));
    expect(tester.getBottomLeft(picker).dy, lessThan(250));
    expect(card, findsNothing);
    await tester.tap(find.text('Summit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final risingTop = tester.getTopLeft(card).dy;
    await waitFor(tester, () => find.text('МЕСТОПОЛОЖЕНИЕ').evaluate().isNotEmpty);
    expect(tester.getTopLeft(card).dy, lessThan(risingTop));
    expect(find.byKey(const Key('map_landmark_target')), findsOneWidget);
    expect(find.byKey(const Key('map_landmark_export')), findsOneWidget);
    expect(tester.getSize(card).width, 640);
    tester.view.physicalSize = const Size(1024, 640);
    await tester.pumpAndSettle();
    expect(tester.getSize(card).width, 1024);
  });

  testWidgets('a crowded picker on a short screen leaves the crosshair and selected point visible', (tester) async {
    tester.view.physicalSize = const Size(320, 280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const anchor = Offset(160, 120);
    const crosshair = Offset(160, 140);
    await pumpButton(
      tester,
      (context, ref) => showMapLandmarkPicker(
        context,
        anchor: anchor,
        crosshair: crosshair,
        items: [for (var i = 0; i < 20; i++) item().copyWith(path: '/point-$i', name: 'Waypoint $i')],
        findParent: (_) => null,
        units: const UnitSettings(),
      ),
    );
    final picker = tester.getRect(find.byKey(const Key('map_landmark_picker')));
    expect(picker.contains(anchor), isFalse);
    expect(picker.overlaps(Rect.fromCenter(center: crosshair, width: 24, height: 24)), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final action in ['Проложить маршрут', 'Другое приложение…']) {
    testWidgets('opening a waypoint with «$action» hands the map its coordinates', (tester) async {
      const channel = MethodChannel('sabyrmap/landmark_documents');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await pumpButton(tester, (context, ref) => showMapLandmarkSheet(context, ref, item()));
      await waitFor(tester, () => find.text('МЕСТОПОЛОЖЕНИЕ').evaluate().isNotEmpty);
      final open = find.byKey(const Key('map_landmark_open'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      await waitFor(tester, () => find.text(action).evaluate().isNotEmpty);
      expect(find.text('Просмотр улиц (Google)'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();

      final call = calls.single;
      expect(call.method, 'openMapLink');
      final link = Uri.parse(call.arguments['uri'] as String);
      if (action == 'Проложить маршрут') {
        expect(link.path, '/maps/dir/');
        expect(link.queryParameters['destination'], '1.0,2.0');
        expect(call.arguments['chooser'], isFalse);
      } else {
        expect(link.scheme, 'geo');
        expect(link.path, '1.0,2.0');
        expect(link.queryParameters['q'], '1.0,2.0(Summit)');
        expect(call.arguments['chooser'], isTrue);
      }
    });
  }

  final image = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j3ZkAAAAASUVORK5CYII=',
  );

  for (final (label, action) in [
    ('short tap', MapLandmarkAction.sheet),
    ('long press', MapLandmarkAction.openPhoto),
    ('parent button', MapLandmarkAction.sheet),
  ]) {
    testWidgets('a nested photo card handles $label from its own action area', (tester) async {
      final parent = item().copyWith(path: '/photos.ldk', name: 'Камеры', type: LandmarkType.ldkFile);
      final child = item().copyWith(path: LandmarkItem.nestedPath(parent.path, 0), name: 'Фототочка');
      MapLandmarkChoice? result;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpButton(tester, (context, _) async {
        result = await showMapLandmarkPicker(
          context,
          anchor: const Offset(160, 280),
          crosshair: const Offset(180, 320),
          items: [child],
          findParent: (path) => path == parent.path ? parent : null,
          units: const UnitSettings(),
          photos: {child.path: image},
        );
      });
      expect(find.byType(Image), findsOneWidget);
      final picker = tester.getRect(find.byKey(const Key('map_landmark_picker')));
      expect(picker.bottom, lessThan(280));
      expect(picker.overlaps(Rect.fromCenter(center: const Offset(180, 320), width: 24, height: 24)), isFalse);

      if (label == 'parent button') {
        await tester.tap(find.byKey(ValueKey('map_landmark_parent_${child.path}')));
      } else if (action == MapLandmarkAction.openPhoto) {
        await tester.longPress(find.byType(Image));
      } else {
        await tester.tap(find.byType(Image));
      }
      await tester.pumpAndSettle();

      expect(result, (item: label == 'parent button' ? parent : child, action: action));
      expect(find.byKey(const Key('map_landmark_picker')), findsNothing);
    });
  }

  testWidgets('the photo shown in the map card opens the attached image in Android', (tester) async {
    const channel = MethodChannel('sabyrmap/landmark_documents');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final photo = (await tester.runAsync(
      () => WaypointEdits(f.services).create(
        name: 'Фототочка',
        type: 'generic',
        note: '',
        color: null,
        lat: 1,
        lng: 2,
        extra: {LandmarkMetadata.waypointPhotoKey: image},
      ),
    ))!;
    await pumpButton(tester, (context, ref) => showMapLandmarkSheet(context, ref, f.services.index.byPath(photo)!));
    final preview = find.byKey(const Key('map_landmark_photo'));
    await waitFor(tester, () => preview.evaluate().isNotEmpty);
    expect(preview, findsOneWidget);
    expect(find.text('ИЗОБРАЖЕНИЕ'), findsOneWidget);
    expect(find.byKey(const Key('map_landmark_target')), findsOneWidget);
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(calls.single.method, 'openWaypointPhoto');
    expect(calls.single.arguments, {'bytes': image});
    expect(find.byKey(const Key('map_landmark_sheet')), findsOneWidget);
  });

  for (final nested in [false, true]) {
    testWidgets('the photo parameter editor saves the attachment and refreshes the card, nested=$nested', (
      tester,
    ) async {
      final metadata = named(
        'Фото',
      ).withEntries({LandmarkMetadata.waypointPhotoKey: image, LandmarkMetadata.commentKey: 'Комментарий'});
      final original = WaypointObject(location: loc(1, 2, elevation: 42), userMetadata: metadata);
      final neighbour = wpt('Соседняя метка', 1.2, 2.4);
      final container = LdkFileObject(userMetadata: named('Группа'), objects: [original, neighbour]);
      final filePath = (await tester.runAsync(
        () => saveObject(f.services, nested ? container : original, f.paths.landmarks),
      ))!;
      final photoPath = nested ? LandmarkItem.nestedPath(filePath, 0) : filePath;
      await pumpButton(
        tester,
        (context, ref) => showMapLandmarkSheet(context, ref, f.services.index.byPath(photoPath)!),
      );
      final picture = find.byKey(const Key('map_landmark_photo'));
      final edit = find.byKey(const Key('map_landmark_edit'));
      final editor = find.byKey(const Key('waypoint_dialog'));
      final name = find.byKey(const Key('waypoint_dialog_name_field'));
      await waitFor(tester, () => picture.evaluate().isNotEmpty);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
      expect(find.text('Редактировать параметры'), findsOneWidget);
      expect(find.byKey(const Key('waypoint_editor_gallery')), findsOneWidget);
      expect(find.byKey(const Key('waypoint_editor_capture')), findsOneWidget);
      expect(tester.widget<TextField>(name).controller!.text, 'Фото');
      await tester.enterText(name, 'Отменённая правка');
      await tester.tap(find.byKey(const Key('waypoint_dialog_cancel')));
      await tester.pumpAndSettle();
      expect(f.services.index.byPath(photoPath)!.name, 'Фото');
      expect(picture, findsOneWidget);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      final updatedPhoto = nested ? image : raster.encodeJpg(raster.Image(width: 16, height: 10));
      if (!nested) {
        const captureChannel = MethodChannel('sabyrmap/waypoint_media');
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(captureChannel, (call) async {
          expect(call.method, 'takePhoto');
          return updatedPhoto;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(captureChannel, null));
        final capture = find.byKey(const Key('waypoint_editor_capture'));
        await tester.ensureVisible(capture);
        await tester.tap(capture);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Обновлённое фото');
      await tester.pump();
      await tester.tap(find.byKey(const Key('waypoint_dialog_ok')));
      final sheet = find.byKey(const Key('map_landmark_sheet'));
      final updatedName = find.descendant(of: sheet, matching: find.text('Обновлённое фото'));
      await waitFor(tester, () => updatedName.evaluate().isNotEmpty, settle: false);
      expect(editor, findsNothing);
      expect(f.services.index.byPath(photoPath)?.name, 'Обновлённое фото');
      expect(updatedName, findsOneWidget);

      final saved = await tester.runAsync(() => f.services.repository.load(filePath));
      final content = saved!.content;
      final point = (nested ? (content as LdkFileObject).objects.first : content) as WaypointObject;
      expect(point.userMetadata.name, 'Обновлённое фото');
      expect(point.userMetadata.waypointPhoto, updatedPhoto);
      if (!nested) {
        expect(Directory(f.paths.pictures).listSync().whereType<File>().single.readAsBytesSync(), updatedPhoto);
      }
      expect(point.userMetadata.comment, 'Комментарий');
      expect(point.location, original.location);
      if (nested) {
        final group = content as LdkFileObject;
        expect(group.userMetadata.name, 'Группа');
        expect(group.objects[1].userMetadata.name, neighbour.userMetadata.name);
        expect((group.objects[1] as WaypointObject).location, neighbour.location);
      }
      expect(editor, findsNothing);
      expect(find.byKey(const Key('map_landmark_sheet')), findsOneWidget);
    });
  }

  for (final (label, action) in [
    ('short tap', MapLandmarkAction.sheet),
    ('long press', MapLandmarkAction.playAudio),
    ('parent button', MapLandmarkAction.sheet),
  ]) {
    testWidgets('a nested audio card handles $label', (tester) async {
      final parent = item().copyWith(path: '/recordings.ldk', name: 'Записи', type: LandmarkType.ldkFile);
      final child = item().copyWith(path: LandmarkItem.nestedPath(parent.path, 0), name: 'Аудиоточка');
      MapLandmarkChoice? result;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpButton(tester, (context, _) async {
        result = await showMapLandmarkPicker(
          context,
          anchor: const Offset(160, 280),
          crosshair: const Offset(180, 320),
          items: [child],
          findParent: (path) => path == parent.path ? parent : null,
          units: const UnitSettings(),
          recordings: {child.path},
        );
      });
      expect(find.byIcon(Icons.mic_none_outlined), findsOneWidget);
      final picker = tester.getRect(find.byKey(const Key('map_landmark_picker')));
      expect(picker.bottom, lessThan(280));

      if (label == 'parent button') {
        await tester.tap(find.byKey(ValueKey('map_landmark_parent_${child.path}')));
      } else if (action == MapLandmarkAction.playAudio) {
        await tester.longPress(find.text('Аудиоточка'));
      } else {
        await tester.tap(find.text('Аудиоточка'));
      }
      await tester.pumpAndSettle();
      expect(result, (item: label == 'parent button' ? parent : child, action: action));
    });
  }

  for (final nested in [false, true]) {
    testWidgets('the audio editor previews, cancels and saves edits, nested=$nested', (tester) async {
      const channel = MethodChannel('sabyrmap/waypoint_media');
      final originalAudio = Uint8List.fromList([0, 0, 0, 8, 102, 116, 121, 112]);
      final newAudio = Uint8List.fromList([...originalAudio, 1]);
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'finishRecording' ? newAudio : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final original = WaypointObject(
        location: loc(1, 2, elevation: 42),
        userMetadata: named('Аудио').withEntries({LandmarkMetadata.waypointAudioKey: originalAudio}),
      );
      final neighbour = wpt('Соседняя метка', 1.2, 2.4);
      final group = LdkFileObject(userMetadata: named('Группа'), objects: [original, neighbour]);
      final filePath = (await tester.runAsync(
        () => saveObject(f.services, nested ? group : original, f.paths.landmarks),
      ))!;
      final itemPath = nested ? LandmarkItem.nestedPath(filePath, 0) : filePath;
      await pumpButton(
        tester,
        (context, ref) => showMapLandmarkSheet(context, ref, f.services.index.byPath(itemPath)!),
      );
      final attachment = find.byKey(const Key('map_landmark_audio'));
      final edit = find.byKey(const Key('map_landmark_edit'));
      final editor = find.byKey(const Key('waypoint_dialog'));
      final name = find.byKey(const Key('waypoint_dialog_name_field'));
      final sheet = find.byKey(const Key('map_landmark_sheet'));
      await waitFor(tester, () => attachment.evaluate().isNotEmpty);
      await tester.ensureVisible(attachment);
      await tester.tap(attachment);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Воспроизвести запись'));
      await tester.pumpAndSettle();
      expect(calls.single.method, 'playAudio');
      expect(calls.single.arguments, originalAudio);
      await tester.tap(find.widgetWithText(TextButton, 'Закрыть'));
      await tester.pumpAndSettle();

      tester.widget<ListView>(find.descendant(of: sheet, matching: find.byType(ListView))).controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(editor, findsOneWidget);
      expect(find.text('Редактировать параметры'), findsOneWidget);
      final detach = find.byTooltip('Убрать аудио из метки');
      await tester.ensureVisible(detach);
      await tester.tap(detach);
      await tester.tap(find.byKey(const Key('waypoint_dialog_cancel')));
      await tester.pumpAndSettle();
      expect(attachment, findsOneWidget);
      expect(sheet, findsOneWidget);

      tester.widget<ListView>(find.descendant(of: sheet, matching: find.byType(ListView))).controller!.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      if (nested) {
        await tester.ensureVisible(detach);
        await tester.tap(detach);
      } else {
        final record = find.byKey(const Key('waypoint_editor_record_audio'));
        await tester.ensureVisible(record);
        await tester.tap(record);
        await tester.pumpAndSettle();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Сохранить запись'));
        await tester.pumpAndSettle();
        expect(calls.map((call) => call.method), ['playAudio', 'startRecording', 'finishRecording']);
      }
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Изменённое аудио');
      await tester.tap(find.byKey(const Key('waypoint_dialog_ok')));
      await waitFor(
        tester,
        () => find.descendant(of: sheet, matching: find.text('Изменённое аудио')).evaluate().isNotEmpty,
      );
      expect(editor, findsNothing);
      expect(sheet, findsOneWidget);
      expect(attachment, nested ? findsNothing : findsOneWidget);
      final saved = await tester.runAsync(() => f.services.repository.load(filePath));
      final content = saved!.content;
      final point = (nested ? (content as LdkFileObject).objects.first : content) as WaypointObject;
      expect(point.userMetadata.name, 'Изменённое аудио');
      expect(point.userMetadata.waypointAudio, nested ? isNull : newAudio);
      expect(point.location, original.location);
      if (nested) {
        final storedGroup = content as LdkFileObject;
        expect(storedGroup.userMetadata.name, 'Группа');
        expect(storedGroup.objects[1], neighbour);
      } else {
        final recording = Directory(f.paths.audio).listSync().whereType<File>().single;
        expect(recording.path, endsWith('.m4a'));
        expect(recording.readAsBytesSync(), newAudio);
      }
    });
  }

  testWidgets('a track in a landmark file opens its own track sheet with statistics', (tester) async {
    final group = (await tester.runAsync(
      () => saveObject(
        f.services,
        LdkFileObject(
          userMetadata: named('Файл ЛБС'),
          objects: [
            TrackObject(
              userMetadata: named('Линия'),
              segments: [
                TrackSegment(locations: [loc(1, 2, elevation: 12), loc(1.2, 2.4, elevation: 40)]),
              ],
            ),
            wpt('Точка', 1, 2),
          ],
        ),
        f.paths.landmarks,
      ),
    ))!;
    final line = f.services.index.byPath(LandmarkItem.nestedPath(group, 0))!;
    final point = f.services.index.byPath(LandmarkItem.nestedPath(group, 1))!;
    await pumpButton(tester, (context, ref) async {
      final picked = await showMapLandmarkPicker(
        context,
        anchor: const Offset(400, 280),
        crosshair: const Offset(400, 300),
        items: [line, point],
        findParent: f.services.index.byPath,
        units: const UnitSettings(),
      );
      if (context.mounted && picked != null) await showMapLandmarkSheet(context, ref, picked.item);
    });
    expect(find.text('Файл ЛБС'), findsOneWidget);
    expect(find.text('Точка'), findsOneWidget);
    await tester.tap(find.text('Линия'));
    await tester.pumpAndSettle();
    await waitFor(tester, () => find.text('ПОДЪЁМ').evaluate().isNotEmpty);
    expect(tester.widget<IconButton>(find.byKey(const Key('map_landmark_profile'))).onPressed, isNotNull);
    expect(find.byKey(const Key('map_landmark_target')), findsNothing);
    expect(find.byKey(const Key('map_landmark_export')), findsOneWidget);
    expect(find.text('ПОДЪЁМ'), findsOneWidget);
  });

  testWidgets('the card of a waypoint inside a landmark file has no edit or delete', (tester) async {
    final nested = item().copyWith(path: LandmarkItem.nestedPath('/m/set.ldk', 0));
    await pumpButton(tester, (context, ref) => showMapLandmarkSheet(context, ref, nested));

    expect(find.text('Summit'), findsOneWidget);
    expect(find.byKey(const Key('map_landmark_edit')), findsNothing);
    expect(find.byKey(const Key('map_landmark_delete')), findsNothing);
  });
}
