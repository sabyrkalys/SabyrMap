import 'dart:convert';

import 'package:app/storage/offline_style_path_migration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const old = '/storage/old/maps';
  const target = '/storage/new/maps/regions';

  test('rewrites local region and overview URLs, preserving templates and remote URLs', () {
    final style = jsonEncode({
      'glyphs': 'file://$old/Город/fonts/{fontstack}/{range}.pbf',
      'sprite': 'file://$old/Город/sprites/sabyr',
      'sources': {
        'region': {'url': 'mbtiles://$old/Город/osm.mbtiles'},
        'overview': {'url': 'mbtiles://$old/Обзор мира/overview.mbtiles'},
        'online': {'tiles': ['https://example.org$old/{z}/{x}/{y}.png']},
      },
    });
    final result = jsonDecode(OfflineStylePathMigration.rewrite(style, {old: target})) as Map;
    expect(result['glyphs'], 'file://$target/Город/fonts/{fontstack}/{range}.pbf');
    expect(result['sprite'], 'file://$target/Город/sprites/sabyr');
    expect(result['sources']['region']['url'], 'mbtiles://$target/Город/osm.mbtiles');
    expect(result['sources']['overview']['url'], 'mbtiles://$target/Обзор мира/overview.mbtiles');
    expect(result['sources']['online']['tiles'], ['https://example.org$old/{z}/{x}/{y}.png']);
  });

  test('uses longest match and does not change similar directory names', () {
    final style = jsonEncode({'a': 'file://$old-extra/a', 'b': 'mbtiles://$old/special/a', 'c': 'file://$old/a'});
    final result = jsonDecode(OfflineStylePathMigration.rewrite(style, {old: target, '$old/special': '/other'})) as Map;
    expect(result['a'], 'file://$old-extra/a');
    expect(result['b'], 'mbtiles:///other/a');
    expect(result['c'], 'file://$target/a');
  });

  test('supports encoded path roots without escaping URL placeholders', () {
    const from = '/old/Карты';
    const to = '/new/Карты';
    final url = 'file://${Uri.encodeFull(from)}/fonts/{fontstack}/{range}.pbf';
    final result = jsonDecode(OfflineStylePathMigration.rewrite(jsonEncode({'glyphs': url}), {from: to})) as Map;
    expect(result['glyphs'], 'file://${Uri.encodeFull(to)}/fonts/{fontstack}/{range}.pbf');
  });

  test('rejects invalid inputs rather than guessing', () {
    expect(() => OfflineStylePathMigration.rewrite('[]', {}), throwsFormatException);
    expect(() => OfflineStylePathMigration.rewrite('{}', {'relative': '/new'}), throwsArgumentError);
    expect(() => OfflineStylePathMigration.rewrite('{}', {'/': '/new'}), throwsArgumentError);
  });
}
