import 'dart:io';

import 'package:path/path.dart' as p;

/// Identifies names that may be MBTiles. A match is not proof of a valid map.
abstract final class MbtilesCandidate {
  static final RegExp _name = RegExp(r'^(.+)\.mbtiles(?:\.[^/\\]+)?$', caseSensitive: false);
  static const List<int> sqliteHeader = [
    0x53,
    0x51,
    0x4c,
    0x69,
    0x74,
    0x65,
    0x20,
    0x66,
    0x6f,
    0x72,
    0x6d,
    0x61,
    0x74,
    0x20,
    0x33,
    0x00,
  ];

  /// Returns a basename ending in lowercase .mbtiles, or null for other names.
  static String? normalizedName(String name) {
    if (name != p.basename(name) || name.contains('\\')) return null;
    final match = _name.firstMatch(name);
    if (match == null || match.group(1)!.trim().isEmpty) return null;
    return '${match.group(1)}.mbtiles';
  }

  /// A matching SQLite signature is necessary, but not sufficient for MBTiles.
  static Future<bool> hasSqliteHeader(File file) async {
    final handle = await file.open();
    try {
      final bytes = await handle.read(sqliteHeader.length);
      if (bytes.length != sqliteHeader.length) return false;
      for (var i = 0; i < bytes.length; i++) {
        if (bytes[i] != sqliteHeader[i]) return false;
      }
      return true;
    } finally {
      await handle.close();
    }
  }
}
