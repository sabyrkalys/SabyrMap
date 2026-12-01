import 'dart:io';

import 'package:app/storage/migration_inventory.dart';
import 'package:app/storage/workspace_migration_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late String legacy;
  late String downloads;
  late String media;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('workspace-plan-');
    legacy = p.join(root.path, 'old');
    downloads = p.join(root.path, 'downloads');
    media = p.join(root.path, 'media');
  });
  tearDown(() async => root.delete(recursive: true));

  Future<void> put(String path, String content) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  test('maps settings, orthophotos, landmarks and custom types without modifying files', () async {
    await put(p.join(legacy, 'settings.json'), 'settings');
    await put(p.join(legacy, 'orthophoto', 'a.mbtiles'), 'map');
    await put(p.join(downloads, 'maps', 'orthophoto', 'b.mbtiles'), 'other map');
    await put(p.join(legacy, 'custom-types', 'icon.png'), 'icon');
    await put(p.join(legacy, 'landmarks', 'point.wpt'), 'point');
    final inventory = await WorkspaceMigrationPlan(
      legacyRoot: legacy,
      downloadRoot: downloads,
      mediaRoot: media,
    ).inspect();
    expect(inventory.hasConflicts, isFalse);
    final targets = inventory.entries.map((e) => p.relative(e.destination, from: media)).toSet();
    expect(targets, {
      'settings.json',
      'maps/orthophoto/a.mbtiles',
      'maps/orthophoto/b.mbtiles',
      'custom-types/icon.png',
      'landmarks/point.wpt',
    });
    expect(await Directory(media).exists(), isFalse);
  });

  test('detects conflicting settings and orthophotos from old and download roots', () async {
    await put(p.join(legacy, 'settings.json'), 'first');
    await put(p.join(downloads, 'settings.json'), 'second');
    await put(p.join(legacy, 'orthophoto', 'a.mbtiles'), 'first map');
    await put(p.join(downloads, 'maps', 'orthophoto', 'a.mbtiles'), 'second map');
    final inventory = await WorkspaceMigrationPlan(
      legacyRoot: legacy,
      downloadRoot: downloads,
      mediaRoot: media,
    ).inspect();
    expect(inventory.entries.where((e) => e.status == MigrationFileStatus.conflict), hasLength(2));
    expect(await File(p.join(legacy, 'settings.json')).readAsString(), 'first');
    expect(await Directory(media).exists(), isFalse);
  });

  test('moves region packages and retains imported map package and export paths', () async {
    await put(p.join(legacy, 'maps', 'Region', 'style.json'), '{}');
    await put(p.join(legacy, 'maps', 'Overview.mbtiles'), 'map');
    await put(p.join(legacy, 'maps', 'import-test', 'map-transfer.json'), '{}');
    await put(p.join(legacy, 'Exports', 'track.gpx'), 'track');
    final plan = WorkspaceMigrationPlan(legacyRoot: legacy, downloadRoot: downloads, mediaRoot: media);
    expect((await plan.inspect()).entries.map((e) => p.relative(e.destination, from: media)), unorderedEquals([
      'maps/regions/Region/style.json', 'maps/Overview.mbtiles', 'maps/import-test/map-transfer.json',
      'landmarks/exports/track.gpx',
    ]));
  });

  test('rejects overlapping roots', () {
    expect(
      () => WorkspaceMigrationPlan(legacyRoot: legacy, downloadRoot: downloads, mediaRoot: p.join(legacy, 'new')),
      throwsArgumentError,
    );
  });
}
