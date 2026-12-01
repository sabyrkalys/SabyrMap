import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/explorer/ldk/ldk_import_flow.dart';
import 'package:app/landmarks/import_export/import/import_result.dart';
import 'package:app/landmarks/import_export/formats/alpine/alpine_ldk_attachments.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../landmarks/services/fixture.dart';
import '../../landmarks/import_export/formats/alpine/alpine_ldk_reader_test.dart' as alpine_fixture;
import '../landmark_test_helpers.dart';

const _gpx = '''<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1">
  <wpt lat="42.87" lon="74.60"><name>Перевал</name></wpt>
  <trk><name>Подъём</name><trkseg>
    <trkpt lat="42.80" lon="74.50"/><trkpt lat="42.81" lon="74.51"/>
  </trkseg></trk>
</gpx>''';

const _kml = '''<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2"><Document>
  <Placemark><name>Лагерь</name><Point><coordinates>74.6,42.87,0</coordinates></Point></Placemark>
  <Placemark><name>Тропа</name><LineString><coordinates>74.5,42.8,0 74.51,42.81,0</coordinates></LineString></Placemark>
</Document></kml>''';

void main() {
  late ServicesFixture f;
  late String inbox;
  late String target;

  setUp(() async {
    f = await ServicesFixture.create();
    inbox = p.join(f.root.path, 'inbox');
    target = p.join(f.paths.landmarks, 'Импорт');
    Directory(inbox).createSync();
  });
  tearDown(() => f.root.deleteSync(recursive: true));

  String write(String name, List<int> bytes) {
    final path = p.join(inbox, name);
    File(path).writeAsBytesSync(bytes);
    return path;
  }

  void expectNativeFiles(ImportResult result) {
    expect(result.success, isTrue, reason: result.errorMessage);
    expect(result.createdPaths, isNotEmpty);
    for (final path in result.createdPaths) {
      expect(File(path).existsSync(), isTrue);
      expect(p.dirname(path), target);
      expect(LandmarkType.fromExtension(p.extension(path)), isNotNull, reason: path);
    }
  }

  test('GPX import groups the separate point and track in one .ldk', () async {
    final result = await LdkImportFlow.importFile(f.services, write('day.gpx', utf8.encode(_gpx)), target);
    expectNativeFiles(result);
    expect(result.createdTypes, [LandmarkType.ldkFile]);
    expect(p.basename(result.createdPaths.single), 'day.gpx.ldk');
    final file = (await f.services.repository.load(result.createdPaths.single)).content as LdkFileObject;
    expect(file.objects.map((object) => object.type), [LandmarkType.waypoint, LandmarkType.track]);
    expect(file.objects.map((object) => object.userMetadata.name), ['Перевал', 'Подъём']);
    expect(f.services.index.items.where((item) => item.filePath == result.createdPaths.single), hasLength(3));
  });

  test('GPX with only points packs both objects together', () async {
    const points =
        '<gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1">'
        '<wpt lat="42.87" lon="74.60"><name>Перевал</name></wpt>'
        '<wpt lat="42.88" lon="74.61"><name>Озеро</name></wpt></gpx>';
    final result = await LdkImportFlow.importFile(f.services, write('points.gpx', utf8.encode(points)), target);
    expectNativeFiles(result);
    final file = (await f.services.repository.load(result.createdPaths.single)).content as LdkFileObject;
    expect(file.objects, hasLength(2));
    expect(file.objects.every((object) => object is WaypointObject), isTrue);
  });

  test('KMZ import creates landmark files the same way', () async {
    final kml = utf8.encode(_kml);
    final kmz = ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes('doc.kml', kml)));
    final result = await LdkImportFlow.importFile(f.services, write('day.kmz', kmz), target);
    expectNativeFiles(result);
    final file = (await f.services.repository.load(result.createdPaths.single)).content as LdkFileObject;
    expect(file.objects.map((object) => object.userMetadata.name), ['Лагерь', 'Тропа']);
  });

  test('an .ldk from outside is checked and copied as is', () async {
    final source = await createLdk(f.services, 'Поход', folder: inbox);
    final result = await LdkImportFlow.importFile(f.services, source, target);
    expectNativeFiles(result);
    expect(result.createdTypes, [LandmarkType.ldkFile]);
    expect(File(result.createdPaths.single).readAsBytesSync(), File(source).readAsBytesSync());
    // Повторный импорт не перезаписывает, а получает суффикс.
    final again = await LdkImportFlow.importFile(f.services, source, target);
    expect(again.createdPaths.single, isNot(result.createdPaths.single));
  });

  test('imports a waypoint-only AlpineQuest LDK and reports external attachments', () async {
    final source = write('alpine.ldk', gzip.decode(base64Decode(alpine_fixture.fixture)));
    final result = await LdkImportFlow.importFile(f.services, source, target);
    expectNativeFiles(result);
    final file = (await f.services.repository.load(result.createdPaths.single)).content as LdkFileObject;
    expect(file.objects, hasLength(2));
    expect(file.folderTree!.children, hasLength(2));
    expect(result.warnings, contains('Фото хранится отдельно от LDK и не было импортировано'));
    expect(result.warnings, contains('Значок хранится отдельно от LDK и не был импортирован'));
  });

  test('selected sidecars can be attached in separate attempts', () async {
    final source = write('manual-sidecars.ldk', gzip.decode(base64Decode(alpine_fixture.fixture)));
    final result = await LdkImportFlow.importFile(f.services, source, target);
    expectNativeFiles(result);
    final path = result.createdPaths.single;
    final photo = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
    final first = await attachSelectedAlpineFiles(path, f.services, {'files_preview.png': photo});
    expect(first, contains('Значок хранится отдельно от LDK и не был импортирован'));
    var file = (await f.services.repository.load(path)).content as LdkFileObject;
    expect(file.objects.first.userMetadata.waypointPhoto, photo);
    final icon = Uint8List.fromList(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"><path d="M0 0h1v1z"/></svg>'));
    final second = await attachSelectedAlpineFiles(path, f.services, {
      'Sabyr-QA-Hierarchy.kmz_files_triangle.svg': icon,
    });
    expect(second, isEmpty);
    file = (await f.services.repository.load(path)).content as LdkFileObject;
    expect(file.objects.first.userMetadata.waypointPhoto, photo);
    expect(file.objects.first.userMetadata.userIcon, isNotNull);
  });

  test('imports accessible AlpineQuest photo and icon sidecars', () async {
    final external = f.root.path;
    final pictures = Directory(p.join(external, 'AlpineQuest Pictures', 'Sabyr-QA-Hierarchy.kmz.ldk'))
      ..createSync(recursive: true);
    final icons = Directory(p.join(external, 'AlpineQuest Icons', 'Imported', 'Sabyr-QA-Hierarchy.kmz'))
      ..createSync(recursive: true);
    final image = [137, 80, 78, 71, 13, 10, 26, 10];
    File(p.join(pictures.path, 'files_preview.png')).writeAsBytesSync(image);
    File(
      p.join(icons.path, 'Sabyr-QA-Hierarchy.kmz_files_triangle.svg'),
    ).writeAsStringSync('<svg xmlns="http://www.w3.org/2000/svg"><path d="M0 0h1v1z"/></svg>');
    final source = write('with-sidecars.ldk', gzip.decode(base64Decode(alpine_fixture.fixture)));
    final result = await LdkImportFlow.importFile(f.services, source, target);
    expectNativeFiles(result);
    final file = (await f.services.repository.load(result.createdPaths.single)).content as LdkFileObject;
    expect(file.objects.first.userMetadata.waypointPhoto, image);
    expect(file.objects.first.userMetadata.userIcon, isNotNull);
    expect(result.warnings, isEmpty);
  });

  test('does not create a partial file for an unsupported AlpineQuest object', () async {
    final bytes = gzip.decode(base64Decode(alpine_fixture.fixture));
    final marker = [0x65, 0x50, 0x50, 0x0a];
    final offset = List.generate(
      bytes.length - marker.length,
      (i) => i,
    ).firstWhere((i) => marker.indexed.every((part) => bytes[i + part.$1] == part.$2));
    bytes[offset] = 0x66;
    final result = await LdkImportFlow.importFile(f.services, write('unsupported.ldk', bytes), target);
    expect(result.success, isFalse);
    expect(result.errorMessage, contains('не поддерживается'));
    expect(Directory(target).existsSync() && Directory(target).listSync().isNotEmpty, isFalse);
  });

  test('a damaged .ldk is refused', () async {
    final result = await LdkImportFlow.importFile(f.services, write('bad.ldk', [1, 2, 3]), target);
    expect(result.success, isFalse);
    expect(Directory(target).existsSync() && Directory(target).listSync().isNotEmpty, isFalse);
  });

  testWidgets('completed import offers browse and detects the same source on retry', (tester) async {
    final source = write('day.gpx', utf8.encode(_gpx));
    String? opened;
    await tester.pumpWidget(
      hostApp(
        f.services,
        (context) => LdkImportFlow.start(
          context,
          f.services,
          target,
          sourcePath: source,
          onBrowse: (path) async => opened = path,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('host_button')));
    await pumpUntil(tester, find.byKey(const Key('ldk_import_result')));
    expect(find.byKey(const Key('ldk_import_progress')), findsNothing);
    await tester.tap(find.byKey(const Key('ldk_import_browse')));
    await tester.pumpAndSettle();
    expect(opened, p.join(target, 'day.gpx.ldk'));
    expect(f.services.onScreen.isOnScreen(opened!), isFalse);
    await tester.tap(find.byKey(const Key('host_button')));
    await pumpUntil(tester, find.text('Импортировать заново'));
    expect(find.text('Открыть'), findsOneWidget);
    expect(Directory(target).listSync(), hasLength(1));
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
  });
}
