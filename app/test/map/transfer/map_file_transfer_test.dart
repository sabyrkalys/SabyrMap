import 'dart:io';

import 'package:app/map/transfer/map_file_transfer.dart';
import 'package:app/map/transfer/mbtiles_candidate.dart';
import 'package:flutter/services.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late String maps;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('map-transfer-test-');
    maps = p.join(root.path, 'maps');
  });
  tearDown(() => root.delete(recursive: true));

  test('installs a calibrated picture as a portable four-corner KMZ overlay', () async {
    const corners = [
      [31.0, 51.0], [32.0, 51.1], [32.2, 50.0], [31.1, 50.1],
    ];
    final installed = await MapFileTransfer.installPicture(
      mapsDirectory: maps,
      name: 'Снимок',
      png: img.encodePng(img.Image(width: 12, height: 8)),
      corners: corners,
    );
    expect(installed.source.name, 'Снимок');
    expect(installed.source.isOverlayOnly, isTrue);
    expect(installed.source.image?.corners, corners);
    expect(installed.bounds, [31.0, 50.0, 32.2, 51.1]);
    expect(await File(installed.path).exists(), isTrue);
    expect(p.extension(installed.path), '.kmz');
  });

  test('installs both maps in AlpineQuest AQX and preserves the outgoing file', () async {
    final definition = await File(p.join(root.path, 'picked.tmp')).writeAsString(r'''
      <aqx version="11">
        <name>Мои карты</name><description>© cartographer</description>
        <source id="TOPO">
          <name>Топокарта</name>
          <zoom-levels z="2-16">
            <server><![CDATA[https://example.com/{$z}/{$x}/{$y}.png]]></server>
          </zoom-levels>
        </source>
        <source id="ROADS" layer="true" opacity="45">
          <name>Дороги</name>
          <zoom-levels z="3-18">
            <server><![CDATA[https://example.com/{$z}/{$x}/{$!y}.png]]></server>
          </zoom-levels>
        </source>
      </aqx>
    ''');
    final installed = await MapFileTransfer.install(
      mapsDirectory: maps,
      path: definition.path,
      displayFilename: 'Ёжик.aqx',
    );
    expect(installed.map((e) => e.source.name), ['Топокарта', 'Дороги']);
    expect(installed.first.source.minZoom, 2);
    expect(installed.first.source.isOverlayOnly, isFalse);
    expect(installed.last.source.tileUrlTemplate, 'https://example.com/{z}/{x}/{y}.png');
    expect(installed.last.source.tms, isTrue);
    expect(installed.last.source.isOverlayOnly, isTrue);
    expect(installed.last.source.defaultOpacity, .45);
    expect(installed.last.source.attribution, '© cartographer');
    expect(p.basename(installed.last.path), 'Yozhik.aqx');
    expect(await File(installed.last.path).readAsBytes(), await definition.readAsBytes());

    final directory = p.dirname(p.dirname(installed.first.path));
    final reloaded = await MapFileTransfer.read(directory);
    expect(reloaded.map((e) => e.source), installed.map((e) => e.source));
    final duplicate = await MapFileTransfer.install(
      mapsDirectory: maps,
      path: definition.path,
      displayFilename: 'Ёжик.aqx',
    );
    expect(duplicate.first.source.id, isNot(installed.first.source.id));
    expect(await File(installed.first.path).exists(), isTrue);
  });

  test('imports a double-extension MBTiles without renaming the source', () async {
    const channel = MethodChannel('sabyrmap/mbtiles');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return {'minZoom': 2, 'maxZoom': 8, 'west': 30.0, 'south': 49.0, 'east': 31.0, 'north': 50.0, 'tileSize': 256};
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final input = await File(p.join(root.path, 'Field.MBTILES.JPG')).writeAsBytes([...MbtilesCandidate.sqliteHeader, 42]);
    final [installed] = await MapFileTransfer.install(mapsDirectory: maps, path: input.path, displayFilename: 'Field.MBTILES.JPG');
    expect(calls.single.method, 'inspectRaster');
    expect(p.basename(installed.path), 'Field.mbtiles');
    expect(await File(installed.path).readAsBytes(), await input.readAsBytes());
    expect(await input.exists(), isTrue);
    expect(installed.source.tileUrlTemplate, 'mbtiles://${installed.path}');
  });

  test('rejects fake MBTiles before native inspection or publishing', () async {
    const channel = MethodChannel('sabyrmap/mbtiles');
    var invoked = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      invoked = true;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final source = await File(p.join(root.path, 'song.mbtiles.mp3')).writeAsString('not sqlite');
    await expectLater(MapFileTransfer.install(mapsDirectory: maps, path: source.path, displayFilename: 'song.mbtiles.mp3'), throwsFormatException);
    expect(invoked, isFalse);
    expect(await source.readAsString(), 'not sqlite');
    expect(await Directory(maps).list().toList(), isEmpty);
  });

  test('packages a KML and its sidecar as a portable KMZ and retains corner coordinates', () async {
    final image = img.encodePng(img.Image(width: 4, height: 3));
    await File(p.join(root.path, 'test image.png')).writeAsBytes(image);
    final kml = await File(p.join(root.path, 'scan.kml')).writeAsString('''
      <kml xmlns="http://www.opengis.net/kml/2.2" xmlns:gx="http://www.google.com/kml/ext/2.2">
        <GroundOverlay><name>Схема &amp; тропы</name><Icon><href>test%20image.png</href></Icon>
          <gx:LatLonQuad><coordinates>30,50 31,50 31.2,51 30,51</coordinates></gx:LatLonQuad>
        </GroundOverlay>
      </kml>
    ''');
    final [file] = await MapFileTransfer.install(mapsDirectory: maps, path: kml.path, displayFilename: 'Схема.kml');
    expect(file.source.isOverlayOnly, isTrue);
    expect(file.source.image!.corners, [
      [30, 51],
      [31.2, 51],
      [31, 50],
      [30, 50],
    ]);
    expect(file.source.name, 'Схема & тропы');
    expect(file.bounds, [30, 50, 31.2, 51]);
    expect(p.basename(file.path), 'Skhema.kmz');
    final portable = File(file.path);
    final archive = ZipDecoder().decodeBytes(await portable.readAsBytes());
    expect(archive.findFile('layer_0.png')!.content, image);
    final [again] = await MapFileTransfer.install(
      mapsDirectory: maps,
      path: portable.path,
      displayFilename: p.basename(portable.path),
    );
    expect(again.source.image!.corners, file.source.image!.corners);
    expect(await File(again.path).readAsBytes(), await portable.readAsBytes());
  });

  test('fails atomically on an invalid KML, without changing previously installed files', () async {
    final input = await File(p.join(root.path, 'broken.kml')).writeAsString('''
      <kml><GroundOverlay><Icon><href>../../private.png</href></Icon>
        <LatLonBox><north>51</north><south>50</south><east>31</east><west>30</west></LatLonBox>
      </GroundOverlay></kml>
    ''');
    await expectLater(
      MapFileTransfer.install(mapsDirectory: maps, path: input.path, displayFilename: 'broken.kml'),
      throwsFormatException,
    );
    expect(await Directory(maps).list().toList(), isEmpty);
    expect(await input.exists(), isTrue);
  });
}
