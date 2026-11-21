/// Computes preference changes without modifying the source preferences.
/// A caller must persist a backup and apply the complete result separately.
class SettingsPathMigration {
  static Map<String, Object> plan(Map<String, Object> preferences, Map<String, String> paths) {
    if (paths.keys.any((key) => key.isEmpty)) throw ArgumentError('Path prefix cannot be empty');
    if (paths.isEmpty) return Map.unmodifiable(preferences);

    final keys = paths.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp('(${keys.map(RegExp.escape).join('|')})' r'(?=[/"\\]|$)');
    String replace(String value) => value.replaceAllMapped(pattern, (match) => paths[match[1]]!);

    final result = <String, Object>{};
    for (final item in preferences.entries) {
      final key = replace(item.key);
      final value = item.value;
      final Object translated;
      if (value is String) {
        translated = replace(value);
      } else if (value is List<String>) {
        translated = [for (final entry in value) replace(entry)];
      } else {
        translated = value;
      }
      if (result.containsKey(key)) {
        throw SettingsPathConflict('Preference keys resolve to the same key: $key');
      }
      result[key] = translated;
    }
    return Map.unmodifiable(result);
  }
}

class SettingsPathConflict implements Exception {
  const SettingsPathConflict(this.message);
  final String message;
  @override
  String toString() => message;
}
