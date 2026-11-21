import 'dart:convert';

import 'package:path/path.dart' as p;

/// Computes a rewritten style without touching the source file. The result
/// still needs to be written and verified before switching the workspace.
class OfflineStylePathMigration {
  static String rewrite(String json, Map<String, String> roots) {
    final mappings = <String, String>{};
    for (final entry in roots.entries) {
      if (!p.posix.isAbsolute(entry.key) || !p.posix.isAbsolute(entry.value)) {
        throw ArgumentError('Style path roots must be absolute');
      }
      final from = p.posix.normalize(entry.key);
      final to = p.posix.normalize(entry.value);
      if (from == '/') throw ArgumentError('The filesystem root cannot be remapped');
      if (mappings.containsKey(from) && mappings[from] != to) {
        throw ArgumentError('Conflicting style path roots');
      }
      mappings[from] = to;
    }

    final prefixes = mappings.keys.toList()..sort((a, b) => b.length.compareTo(a.length));

    String rewriteString(String value) {
      for (final scheme in const ['mbtiles://', 'file://']) {
        if (!value.startsWith(scheme)) continue;
        final path = value.substring(scheme.length);
        for (final from in prefixes) {
          // Paths in installed styles are normally unescaped. Support encoded
          // paths too while retaining style placeholders such as {fontstack}.
          for (final encoded in [false, true]) {
            final prefix = encoded ? Uri.encodeFull(from) : from;
            if (!path.startsWith(prefix)) continue;
            final rest = path.substring(prefix.length);
            if (rest.isNotEmpty && !rest.startsWith('/') && !rest.startsWith('?') && !rest.startsWith('#')) continue;
            final replacement = mappings[from]!;
            return scheme + (encoded ? Uri.encodeFull(replacement) : replacement) + rest;
          }
        }
      }
      return value;
    }

    Object? visit(Object? value) => switch (value) {
      String text => rewriteString(text),
      List<dynamic> values => values.map(visit).toList(),
      Map<String, dynamic> values => values.map((key, entry) => MapEntry(key, visit(entry))),
      _ => value,
    };

    final decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic>) throw const FormatException('Offline style must be a JSON object');
    return jsonEncode(visit(decoded));
  }
}
