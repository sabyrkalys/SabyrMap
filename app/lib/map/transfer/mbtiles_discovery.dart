import 'dart:io';

import 'package:path/path.dart' as p;

import 'mbtiles_candidate.dart';

enum MbtilesDiscoveryStatus { candidate, recentlyModified, invalid, changed, inaccessible }

class DiscoveredMbtiles {
  const DiscoveredMbtiles(this.path, this.normalizedName, this.status);
  final String path;
  final String normalizedName;
  final MbtilesDiscoveryStatus status;
}

/// Read-only discovery. A quiet timestamp and SQLite header do not establish
/// that a USB transfer is complete or that a database is a usable MBTiles map.
/// Candidates must still be validated before copying or opening.
class MbtilesDiscovery {
  const MbtilesDiscovery({this.quietPeriod = const Duration(minutes: 2)});

  final Duration quietPeriod;

  Future<List<DiscoveredMbtiles>> scan(Directory directory, {DateTime? now}) async {
    final result = <DiscoveredMbtiles>[];
    if (await FileSystemEntity.type(directory.path, followLinks: false) != FileSystemEntityType.directory) {
      return result;
    }
    await for (final entity in directory.list(followLinks: false)) {
      final name = MbtilesCandidate.normalizedName(p.basename(entity.path));
      if (name == null) continue;
      try {
        if (await FileSystemEntity.type(entity.path, followLinks: false) != FileSystemEntityType.file) continue;
        final file = File(entity.path);
        final before = await file.stat();
        if (before.size == 0 || (now ?? DateTime.now()).difference(before.modified) < quietPeriod) {
          result.add(DiscoveredMbtiles(entity.path, name, MbtilesDiscoveryStatus.recentlyModified));
          continue;
        }
        final validHeader = await MbtilesCandidate.hasSqliteHeader(file);
        final after = await file.stat();
        if (before.size != after.size || before.modified != after.modified || after.type != FileSystemEntityType.file) {
          result.add(DiscoveredMbtiles(entity.path, name, MbtilesDiscoveryStatus.changed));
        } else {
          result.add(DiscoveredMbtiles(
            entity.path,
            name,
            validHeader ? MbtilesDiscoveryStatus.candidate : MbtilesDiscoveryStatus.invalid,
          ));
        }
      } on FileSystemException {
        result.add(DiscoveredMbtiles(entity.path, name, MbtilesDiscoveryStatus.inaccessible));
      }
    }
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }
}
