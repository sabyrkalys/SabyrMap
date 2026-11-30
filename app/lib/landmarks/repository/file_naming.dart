import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/landmarks/models/landmark_type.dart';
import 'package:path/path.dart' as p;

/// Имена файлов меток: читаемые, из имени объекта и времени создания.
/// Без хешей и UUID.
abstract final class FileNaming {
  /// Максимальная длина основы имени, в символах.
  static const int maxBaseLength = 64;

  /// Основа, если имя пустое или после очистки ничего не осталось.
  static const String untitled = 'untitled';

  static final RegExp _forbidden = RegExp(r'[\\/:*?"<>|]');
  static final RegExp _control = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _whitespace = RegExp(r'\s+');
  static final RegExp _nonAsciiFilename = RegExp(r'[^a-zA-Z0-9 ._()-]+');
  static const _russian = {
    'а': 'a',
    'б': 'b',
    'в': 'v',
    'г': 'g',
    'д': 'd',
    'е': 'e',
    'ё': 'yo',
    'ж': 'zh',
    'з': 'z',
    'и': 'i',
    'й': 'y',
    'к': 'k',
    'л': 'l',
    'м': 'm',
    'н': 'n',
    'о': 'o',
    'п': 'p',
    'р': 'r',
    'с': 's',
    'т': 't',
    'у': 'u',
    'ф': 'f',
    'х': 'kh',
    'ц': 'ts',
    'ч': 'ch',
    'ш': 'sh',
    'щ': 'shch',
    'ъ': '',
    'ы': 'y',
    'ь': '',
    'э': 'e',
    'ю': 'yu',
    'я': 'ya',
  };
  static Future<void>? _pendingWrite;

  /// Сохраняет регистр, пробелы и расширение исходного файла при переносе.
  static String safeBasename(String name) {
    final cleaned = name.replaceAll(_forbidden, '').replaceAll(_control, '').trim().replaceFirst(RegExp(r'^\.+'), '');
    final result = StringBuffer();
    var bytes = 0;
    for (final rune in cleaned.runes) {
      final character = String.fromCharCode(rune);
      bytes += utf8.encode(character).length;
      if (bytes > 200) break;
      result.write(character);
    }
    return result.isEmpty ? untitled : result.toString();
  }

  /// Имя для обмена файлами: ASCII, с транслитерацией русских названий.
  static String exportBasename(String name) {
    final transliterated = StringBuffer();
    for (final rune in name.runes) {
      final character = String.fromCharCode(rune);
      final lower = character.toLowerCase();
      final latin = _russian[lower];
      if (latin == null) {
        transliterated.write(character);
      } else if (latin.isNotEmpty) {
        transliterated.write(character == lower ? latin : latin[0].toUpperCase() + latin.substring(1));
      }
    }
    final clean = transliterated
        .toString()
        .replaceAll(_nonAsciiFilename, '_')
        .replaceAll(RegExp(r'^[ ._-]+|[ ._-]+$'), '');
    return safeBasename(clean);
  }

  /// Сериализует выбор имени и запись, чтобы параллельные операции
  /// внутри приложения не заняли один и тот же путь.
  static Future<String> writeUnique(String directory, String filename, Future<void> Function(String) write) async {
    final pending = _pendingWrite;
    final turn = Completer<void>();
    _pendingWrite = turn.future;
    try {
      if (pending != null) await pending;
      final path = await resolveCollision(directory, filename);
      await write(path);
      return path;
    } finally {
      if (identical(_pendingWrite, turn.future)) _pendingWrite = null;
      turn.complete();
    }
  }

  /// Безопасная основа имени файла из имени объекта: нижний регистр,
  /// пробелы → `_`, без `\ / : * ? " < > |`, не длиннее 64 символов.
  ///
  /// Decision: подряд идущие пробелы дают один `_`, пробелы по краям
  /// отбрасываются; управляющие символы и ведущие точки (скрытые файлы)
  /// удаляются; обрезка идёт по символам Unicode, а не по байтам.
  static String baseFromName(String name) {
    var base = name
        .replaceAll(_forbidden, '')
        .replaceAll(_control, '')
        .trim()
        .replaceAll(_whitespace, '_')
        .toLowerCase()
        .replaceFirst(RegExp(r'^\.+'), '');
    final runes = base.runes.toList();
    if (runes.length > maxBaseLength) base = String.fromCharCodes(runes.take(maxBaseLength));
    return base.isEmpty ? untitled : base;
  }

  /// Полное имя файла: `<base>_<timestamp_ms>.<ext>`.
  static String filename(String name, LandmarkType type, {DateTime? at}) {
    final ms = (at ?? DateTime.now()).millisecondsSinceEpoch;
    return '${baseFromName(name)}_$ms.${type.extension}';
  }

  /// Свободный абсолютный путь для [filename] в [dir]: если имя занято,
  /// перед расширением добавляется `_1`, `_2`, ...
  ///
  /// Кандидат подбирается синхронной проверкой, затем перепроверяется
  /// асинхронно; если за это время файл появился, подбор повторяется.
  /// Decision: файл не резервируется, поэтому между возвратом пути и
  /// записью гонка остаётся возможной; при именах с временем в мс она
  /// практически исключена.
  static Future<String> resolveCollision(String dir, String filename) async {
    final ext = p.extension(filename);
    final stem = p.basenameWithoutExtension(filename);
    var index = 0;
    while (true) {
      String candidate;
      do {
        candidate = p.join(dir, index == 0 ? filename : '${stem}_$index$ext');
        index++;
      } while (FileSystemEntity.typeSync(candidate, followLinks: false) != FileSystemEntityType.notFound);
      if (await FileSystemEntity.type(candidate, followLinks: false) == FileSystemEntityType.notFound) return candidate;
    }
  }
}
