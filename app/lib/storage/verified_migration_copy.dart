import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'migration_journal.dart';

typedef ExclusiveFileCopy = Future<void> Function(String source, String destination);

/// Prepares one verified copy while all readers still use the old workspace.
/// Incomplete destination files are retained and reported as conflicts.
class VerifiedMigrationCopy {
  VerifiedMigrationCopy(this.journal, {ExclusiveFileCopy? copyExclusive})
    : _copyExclusive = copyExclusive ?? _nativeCopyExclusive;

  final MigrationJournal journal;
  final ExclusiveFileCopy _copyExclusive;

  static Future<void> _nativeCopyExclusive(String source, String destination) async {
    await const MethodChannel('sabyrmap/storage').invokeMethod<void>('copyExclusive', {
      'source': source,
      'destination': destination,
    });
  }

  /// Call serially. Source and destination trees must already be validated.
  Future<void> copy(File source, File destination, {int? expectedSize, String? expectedSha256}) async {
    final from = p.normalize(p.absolute(source.path));
    final to = p.normalize(p.absolute(destination.path));
    if (p.equals(from, to)) throw ArgumentError('Source and destination must differ');
    if (await FileSystemEntity.type(from, followLinks: false) != FileSystemEntityType.file) {
      throw FileSystemException('Source is not a regular file', from);
    }
    final size = await source.length();
    final digest = await _digest(source);
    if (await source.length() != size || (expectedSize != null && expectedSize != size) ||
        (expectedSha256 != null && expectedSha256 != digest)) {
      throw FileSystemException('Source changed since inventory', from);
    }
    final records = await journal.read();
    final previous = records.where((e) => e.source == from && e.destination == to).lastOrNull;
    if (previous != null && (previous.size != size || previous.sha256 != digest)) {
      throw FileSystemException('Source differs from migration journal', from);
    }
    MigrationJournalEntry entry(MigrationJournalPhase phase) => MigrationJournalEntry(
      source: from,
      destination: to,
      size: size,
      sha256: digest,
      phase: phase,
    );
    if (previous == null) await journal.append(entry(MigrationJournalPhase.started));

    final destinationType = await FileSystemEntity.type(to, followLinks: false);
    if (destinationType == FileSystemEntityType.notFound) {
      if (previous != null && previous.phase != MigrationJournalPhase.started) {
        throw FileSystemException('Previously verified destination is missing', to);
      }
      await destination.parent.create(recursive: true);
      await _copyExclusive(from, to);
    } else if (destinationType != FileSystemEntityType.file) {
      throw FileSystemException('Destination is not a regular file', to);
    }

    if (await FileSystemEntity.type(to, followLinks: false) != FileSystemEntityType.file ||
        await destination.length() != size || await _digest(destination) != digest ||
        await source.length() != size || await _digest(source) != digest) {
      throw FileSystemException('Copy incomplete, conflicting, or source changed', to);
    }
    if (previous == null || previous.phase == MigrationJournalPhase.started) {
      await journal.append(entry(MigrationJournalPhase.verified));
    }
    if (previous == null || previous.phase != MigrationJournalPhase.published) {
      await journal.append(entry(MigrationJournalPhase.published));
    }
  }

  static Future<String> _digest(File file) async => (await sha256.bind(file.openRead()).first).toString();
}
