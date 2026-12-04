import 'dart:convert';
import 'dart:io';

import 'package:app/landmarks/settings/app_settings.dart';
import 'package:app/map/tools/crs_catalog.dart';
import 'package:app/map/tools/crs_definition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proj4dart/proj4dart.dart' as proj;
import 'package:shared_preferences/shared_preferences.dart';

const _utm = '+proj=utm +zone=33 +datum=WGS84 +units=m +no_defs';
Map<String, dynamic> get _smallCatalog => {
  'groups': [
    {'id': 'utm', 'label': 'UTM ZONES'},
  ],
  'entries': [
    CrsDefinition(id: 'EPSG:32633', name: 'WGS 84 / UTM zone 33N', definition: _utm, groups: const ['utm']).toJson(),
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(await SharedPreferences.getInstance());
  });

  test('every enabled catalog CRS matches independent PROJ samples', () async {
    final catalog = await CrsCatalog.load();
    addTearDown(catalog.dispose);
    final samples = jsonDecode(File('test/map/tools/fixtures/crs_proj_reference.json').readAsStringSync()) as Map;
    var checked = 0;
    for (final crs in catalog.entries.values.where((e) => e.available)) {
      final references = samples[crs.id] as List?;
      expect(references, isNotNull, reason: crs.id);
      for (final sample in references!) {
        final lon = (sample['lon'] as num).toDouble(), lat = (sample['lat'] as num).toDouble();
        final x = (sample['x'] as num).toDouble(), y = (sample['y'] as num).toDouble();
        final first = crs.axes == 'ne' ? y : x, second = crs.axes == 'ne' ? x : y;
        final actual = crs.unproject(first, second);
        expect(actual, isNotNull, reason: crs.id);
        expect(crsDistance(actual!, (latitude: lat, longitude: lon)), lessThanOrEqualTo(2), reason: crs.id);
        final point = crs.project(lat, lon)!;
        expect((point.first - first).abs() * crs.metersPerUnit, lessThanOrEqualTo(2), reason: crs.id);
        expect((point.second - second).abs() * crs.metersPerUnit, lessThanOrEqualTo(2), reason: crs.id);
      }
      checked++;
    }
    expect(checked, greaterThan(4800));
    expect(catalog.groups, hasLength(82));
    expect(catalog.groups.take(4).map((g) => g.id), ['AL', 'AR', 'AU', 'AT']);
    expect(catalog.groups.map((g) => g.id), containsAll(['europe', 'RU', 'PY', 'SY']));
    expect(catalog.inGroup('utm'), hasLength(120));
    for (final code in ['EPSG:27700', 'EPSG:28407', 'EPSG:3413', 'EPSG:3031']) {
      expect(catalog.byId(code)!.available, isTrue, reason: code);
    }
  });

  test('known EPSG lookup is offline and does not create an imported duplicate', () async {
    final catalog = CrsCatalog.fromJson(
      _smallCatalog,
      settings: settings,
      fetch: (_, _) => throw StateError('must not fetch'),
    );
    addTearDown(catalog.dispose);
    final crs = await catalog.importDescription('32633');
    expect(crs.id, 'EPSG:32633');
    expect(catalog.imported, isEmpty);
    final point = crs.parse('X = 500000 Y = 4649776')!;
    expect(crsDistance(point, (latitude: 42, longitude: 15)), lessThan(1));
    expect(crs.parse('X = 500000 Y = 4649776 Z = 0'), isNull);
    expect(crs.parse('NaN 100'), isNull);
  });

  test('PROJ import persists and deletion preserves the packaged catalog', () async {
    final catalog = CrsCatalog.fromJson(_smallCatalog, settings: settings);
    addTearDown(catalog.dispose);
    final crs = await catalog.importDescription(_utm);
    expect(crs.imported, isTrue);
    expect(catalog.imported, hasLength(1));
    final restored = CrsCatalog.fromJson(_smallCatalog, settings: settings);
    addTearDown(restored.dispose);
    expect(restored.imported.single.id, crs.id);
    expect(restored.imported.single.project(0, 15)!.first, closeTo(500000, .001));
    await restored.removeImported({crs.id, 'EPSG:32633'});
    expect(restored.imported, isEmpty);
    expect(restored.byId('EPSG:32633'), isNotNull);
    final again = CrsCatalog.fromJson(_smallCatalog, settings: settings);
    addTearDown(again.dispose);
    expect(again.imported, isEmpty);
  });

  test('a hidden bundled identifier remains available in imports after restart', () async {
    final data = _smallCatalog;
    (data['entries'] as List).add(
      CrsDefinition(id: 'EPSG:99999', name: 'Hidden grid', definition: _utm, groups: const ['hidden']).toJson(),
    );
    final catalog = CrsCatalog.fromJson(data, settings: settings, fetch: (_, _) => throw StateError('offline'));
    addTearDown(catalog.dispose);
    final item = await catalog.importDescription('99999');
    expect(item.imported, isTrue);
    expect(catalog.imported.single.id, item.id);
    final restored = CrsCatalog.fromJson(data, settings: settings);
    addTearDown(restored.dispose);
    expect(restored.byId(item.id)!.imported, isTrue);
    await restored.removeImported({item.id});
    expect(restored.imported, isEmpty);
    expect(restored.byId(item.id)!.available, isTrue);
    expect(restored.byId(item.id)!.imported, isFalse);
    expect(restored.byId('EPSG:32633'), isNotNull);
  });

  test('WKT import works without replacing global WGS84', () async {
    final before = proj.Projection.WGS84;
    final catalog = CrsCatalog.fromJson(_smallCatalog, settings: settings);
    addTearDown(catalog.dispose);
    const wkt =
        'PROJCS["QA grid",GEOGCS["WGS 84",DATUM["WGS_1984",SPHEROID["WGS 84",6378137,298.257223563]],'
        'PRIMEM["Greenwich",0],UNIT["degree",0.0174532925199433]],PROJECTION["Transverse_Mercator"],'
        'PARAMETER["latitude_of_origin",0],PARAMETER["central_meridian",15],PARAMETER["scale_factor",0.9996],'
        'PARAMETER["false_easting",500000],PARAMETER["false_northing",0],UNIT["metre",1]]';
    final crs = await catalog.importDescription(wkt);
    expect(crs.name, 'QA grid');
    expect(crs.project(0, 15)!.first, closeTo(500000, .001));
    expect(proj.Projection.WGS84, same(before));
    expect(proj.Projection.get('EPSG:4326'), same(before));
  });

  test('remote identifiers are fetched only on explicit import and cached locally', () async {
    var calls = 0;
    final catalog = CrsCatalog.fromJson(
      _smallCatalog,
      settings: settings,
      fetch: (authority, code) async {
        calls++;
        expect(authority, 'ESRI');
        expect(code, '999999');
        return _utm;
      },
    );
    addTearDown(catalog.dispose);
    final first = await catalog.importDescription('ESRI:999999');
    final second = await catalog.importDescription('ESRI:999999');
    expect(calls, 1);
    expect(first.id, second.id);
    expect(catalog.imported, hasLength(1));
  });

  test('invalid descriptions and failed network lookup do not save anything', () async {
    final catalog = CrsCatalog.fromJson(
      _smallCatalog,
      settings: settings,
      fetch: (_, _) => throw const SocketException('offline'),
    );
    addTearDown(catalog.dispose);
    for (final value in [
      '',
      'not a projection',
      '+proj=not-real',
      '+proj=utm +zone=33 +datum=WGS84 +nadgrids=missing.gsb',
    ]) {
      await expectLater(catalog.importDescription(value), throwsA(isA<CrsImportException>()));
    }
    await expectLater(
      catalog.importDescription('SR-ORG:6864'),
      throwsA(isA<CrsImportException>().having((e) => e.reason, 'reason', CrsImportFailure.network)),
    );
    expect(catalog.imported, isEmpty);
  });

  test('grad geographic axes retain their declared units and order', () {
    final crs = CrsDefinition(
      id: 'test:grad',
      name: 'Grads',
      definition: '+proj=longlat +datum=WGS84',
      geographic: true,
      axes: 'ne',
      degreesPerUnit: .9,
    );
    final value = crs.project(45, 9)!;
    expect(value.first, closeTo(50, .000001));
    expect(value.second, closeTo(10, .000001));
    expect(crs.unproject(50, 10), (latitude: 45.0, longitude: 9.0));
  });
  test('explicit PROJ units are respected and misspelled units or ellipsoids are rejected', () async {
    final catalog = CrsCatalog.fromJson(_smallCatalog, settings: settings);
    addTearDown(catalog.dispose);
    final kilometers = await catalog.importDescription('+proj=utm +zone=33 +datum=WGS84 +units=km');
    expect(kilometers.project(0, 15)!.first, closeTo(500, .000001));
    for (final text in [
      '+proj=utm +zone=33 +datum=WGS84 +units=banana',
      '+proj=utm +zone=33 +ellps=does-not-exist +units=m',
    ]) {
      await expectLater(catalog.importDescription(text), throwsA(isA<CrsImportException>()));
    }
  });
}
