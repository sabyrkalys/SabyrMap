import 'dart:convert';
import 'dart:io';

/// Append-only migration log. An incomplete or malformed record is an error:
/// recovery must not infer that a copy completed from a damaged journal.
class MigrationJournal {
  MigrationJournal(this.file);
  final File file;

  Future<List<MigrationJournalEntry>> read() async {
    if (!await file.exists()) return const [];
    final text = await file.readAsString();
    if (text.isEmpty) return const [];
    if (!text.endsWith('\n')) throw const FormatException('Incomplete migration journal');
    final entries = <MigrationJournalEntry>[];
    final latest = <(String, String), MigrationJournalEntry>{};
    for (final line in const LineSplitter().convert(text)) {
      final value = jsonDecode(line);
      if (value is! Map<String, dynamic>) throw const FormatException('Invalid migration journal record');
      final entry = MigrationJournalEntry.fromJson(value);
      final key = (entry.source, entry.destination);
      if (!_validTransition(latest[key], entry)) throw const FormatException('Invalid migration journal transition');
      latest[key] = entry;
      entries.add(entry);
    }
    return List.unmodifiable(entries);
  }

  /// The caller must serialize access and supply a journal in private storage.
  Future<void> append(MigrationJournalEntry entry) async {
    MigrationJournalEntry.fromJson(entry.toJson());
    final entries = await read();
    final last = entries.where((e) => e.source == entry.source && e.destination == entry.destination).lastOrNull;
    if (!_validTransition(last, entry)) throw StateError('Invalid migration journal transition');
    await file.parent.create(recursive: true);
    final handle = await file.open(mode: FileMode.append);
    try {
      await handle.writeString('${jsonEncode(entry.toJson())}\n');
      await handle.flush();
    } finally {
      await handle.close();
    }
  }

  static bool _validTransition(MigrationJournalEntry? previous, MigrationJournalEntry next) {
    if (previous == null) return next.phase == MigrationJournalPhase.started;
    if (previous.sha256 != next.sha256 || previous.size != next.size) return false;
    return switch (previous.phase) {
      MigrationJournalPhase.started => next.phase == MigrationJournalPhase.verified,
      MigrationJournalPhase.verified => next.phase == MigrationJournalPhase.published,
      MigrationJournalPhase.published => false,
    };
  }
}

enum MigrationJournalPhase { started, verified, published }

class MigrationJournalEntry {
  const MigrationJournalEntry({
    required this.source,
    required this.destination,
    required this.size,
    required this.sha256,
    required this.phase,
  });

  final String source;
  final String destination;
  final int size;
  final String sha256;
  final MigrationJournalPhase phase;

  Map<String, Object> toJson() => {
    'source': source,
    'destination': destination,
    'size': size,
    'sha256': sha256,
    'phase': phase.name,
  };

  factory MigrationJournalEntry.fromJson(Map<String, dynamic> json) {
    final source = json['source'];
    final destination = json['destination'];
    final size = json['size'];
    final hash = json['sha256'];
    final phase = json['phase'];
    if (source is! String || source.isEmpty || destination is! String || destination.isEmpty ||
        size is! int || size < 0 || hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
        phase is! String) {
      throw const FormatException('Invalid migration journal fields');
    }
    final selected = MigrationJournalPhase.values.where((e) => e.name == phase).firstOrNull;
    if (selected == null) throw const FormatException('Invalid migration journal phase');
    return MigrationJournalEntry(source: source, destination: destination, size: size, sha256: hash, phase: selected);
  }
}
