import 'package:app/storage/settings_path_migration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps keys and values, including JSON and string lists', () {
    final input = <String, Object>{
      '/old/landmarks/a': '/old/landmarks/a',
      'json': '{"uri":"mbtiles:///old/maps/r/map.mbtiles"}',
      'list': <String>['/old/landmarks/a', '/elsewhere'],
      'flag': true,
    };
    final result = SettingsPathMigration.plan(input, {'/old': '/new'});
    expect(result['/new/landmarks/a'], '/new/landmarks/a');
    expect(result['json'], '{"uri":"mbtiles:///new/maps/r/map.mbtiles"}');
    expect(result['list'], ['/new/landmarks/a', '/elsewhere']);
    expect(result['flag'], true);
    expect(input.containsKey('/old/landmarks/a'), isTrue);
  });

  test('matches the longest prefix and respects path component boundary', () {
    final result = SettingsPathMigration.plan({
      'a': '/old/maps/r',
      'b': '/old/maps-extra',
    }, {'/old': '/new', '/old/maps': '/new/maps/regions'});
    expect(result['a'], '/new/maps/regions/r');
    expect(result['b'], '/new/maps-extra');
  });

  test('reports preference-key collision without mutating input', () {
    final values = <String, Object>{'/old/key': 'old', '/new/key': 'existing'};
    expect(() => SettingsPathMigration.plan(values, {'/old': '/new'}), throwsA(isA<SettingsPathConflict>()));
    expect(values, {'/old/key': 'old', '/new/key': 'existing'});
  });

  test('rejects an empty source prefix', () {
    expect(() => SettingsPathMigration.plan({'a': 'b'}, {'': '/new'}), throwsArgumentError);
  });
}
