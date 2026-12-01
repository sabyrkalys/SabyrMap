import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/maps/file_maps/map_bounds.dart';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'kml_overlay_descriptor.dart';

/// Наложения-картинки из KML/KMZ (`GroundOverlay` с `Icon/href` и
/// `LatLonBox`). Из KMZ картинки распаковываются во временную папку —
/// оттуда их забирает [ImageOverlayInstaller].
class KmlOverlayParser {
  KmlOverlayParser({Directory? tempRoot, this.strictImages = false}) : _tempRoot = tempRoot;

  final Directory? _tempRoot;
  final bool strictImages;
  static const maxArchiveBytes = 128 * 1024 * 1024;
  static const maxImageBytes = 32 * 1024 * 1024;
  static const _maxKmlBytes = 4 * 1024 * 1024;

  /// Неверный файл — [FormatException]. Наложения без картинки на диске
  /// (адрес в сети, нет в архиве) пропускаются.
  Future<List<KmlOverlayDescriptor>> parse(String path, {String? imageDirectory, bool? expectZip}) async {
    final Uint8List bytes;
    try {
      final file = File(path);
      if (await file.length() > maxArchiveBytes) throw const FormatException('Файл наложений превышает 128 МБ');
      bytes = await file.readAsBytes();
    } on FileSystemException catch (e) {
      throw FormatException('Cannot read ${p.basename(path)}: ${e.message}');
    }
    final isZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B && bytes[2] == 3 && bytes[3] == 4;
    if (expectZip != null && expectZip != isZip) {
      throw FormatException(expectZip ? 'Файл KMZ должен быть ZIP-архивом' : 'Выберите архив с расширением KMZ');
    }
    if (!isZip) {
      if (bytes.length > _maxKmlBytes) throw const FormatException('Документ KML превышает 4 МБ');
      return _parseKml(
        utf8.decode(bytes, allowMalformed: true),
        (href) => _local(imageDirectory ?? p.dirname(path), href),
      );
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object catch (e) {
      throw FormatException('Invalid KMZ: $e');
    }
    final kml = _archiveDocument(archive);
    final temp = await (_tempRoot ?? Directory.systemTemp).createTemp('sabyrmap_overlay_');
    final extracted = <String, String>{};
    var total = 0;
    return _parseKml(utf8.decode(kml.content, allowMalformed: true), (href) {
      final name = p.posix.normalize(p.posix.join(p.posix.dirname(kml.name), href));
      if (p.posix.isAbsolute(name) || name == '..' || name.startsWith('../')) return null;
      if (extracted[name] case final path?) return path;
      final entry = archive.findFile(name);
      if (entry == null || !entry.isFile || entry.isSymbolicLink) return null;
      total += entry.size;
      if (entry.size > maxImageBytes || total > maxArchiveBytes) {
        throw const FormatException('Изображения внутри KMZ превышают допустимый размер');
      }
      final out = File(p.join(temp.path, '${extracted.length}${p.extension(name).toLowerCase()}'));
      out.writeAsBytesSync(entry.content);
      return extracted[name] = out.path;
    });
  }

  /// Reads only the KML document from a KMZ, without unpacking its images.
  static Future<List<({String href, String binding, String? author})>> readMetadata(String path) async {
    final file = File(path);
    final int size = await file.length();
    final String text;
    if (p.extension(path).toLowerCase() == '.kmz') {
      if (size > maxArchiveBytes) throw const FormatException('Файл наложений превышает 128 МБ');
      final input = InputFileStream(path);
      try {
        final document = _archiveDocument(ZipDecoder().decodeStream(input));
        text = utf8.decode(document.content, allowMalformed: true);
      } finally {
        await input.close();
      }
    } else {
      if (size > _maxKmlBytes) throw const FormatException('Документ KML превышает 4 МБ');
      text = await file.readAsString();
    }
    final document = _kmlDocument(text);
    final entries = _overlays(document)
        .where(
          (element) =>
              _text(_child(element, 'Icon'), 'href') != null &&
              (_child(element, 'LatLonBox') != null || _child(element, 'LatLonQuad') != null),
        )
        .toList();
    final sorted = entries.asMap().entries.toList()
      ..sort((a, b) {
        int order(XmlElement element) => int.tryParse(_text(element, 'drawOrder') ?? '') ?? 0;
        final result = order(a.value).compareTo(order(b.value));
        return result == 0 ? a.key.compareTo(b.key) : result;
      });
    return [
      for (final entry in sorted)
        (
          href: _text(_child(entry.value, 'Icon'), 'href')!,
          binding: _child(entry.value, 'LatLonQuad') == null ? 'KML_LATLONBOX' : 'KML_LATLONQUAD',
          author:
              _text(_child(entry.value, 'author'), 'name') ??
              _text(_child(_child(document.rootElement, 'Document'), 'author'), 'name'),
        ),
    ];
  }

  static ArchiveFile _archiveDocument(Archive archive) {
    final kml =
        archive.findFile('doc.kml') ??
        archive.files.where((f) => f.isFile && f.name.toLowerCase().endsWith('.kml')).firstOrNull;
    if (kml == null || !kml.isFile || kml.isSymbolicLink) throw const FormatException('В архиве KMZ отсутствует KML');
    if (kml.size > _maxKmlBytes) throw const FormatException('Документ KML превышает 4 МБ');
    return kml;
  }

  static XmlDocument _kmlDocument(String text) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text);
    } on XmlException catch (e) {
      throw FormatException('Invalid KML: ${e.message}');
    }
    if (doc.rootElement.localName != 'kml') throw const FormatException('Not a KML document');
    return doc;
  }

  static Iterable<XmlElement> _overlays(XmlDocument doc) =>
      doc.descendantElements.where((element) => element.localName == 'GroundOverlay');

  List<KmlOverlayDescriptor> _parseKml(String text, String? Function(String href) resolve) {
    final doc = _kmlDocument(text);
    final out = <KmlOverlayDescriptor>[];
    for (final overlay in _overlays(doc)) {
      final href = _text(_child(overlay, 'Icon'), 'href');
      final box = _child(overlay, 'LatLonBox');
      final quad = _child(overlay, 'LatLonQuad');
      if (href == null || (box == null && quad == null)) {
        if (strictImages) throw const FormatException('У наложения отсутствует изображение или привязка');
        continue;
      }
      final link = Uri.tryParse(href);
      final image = link == null || link.hasScheme || link.hasAuthority || link.path.startsWith('/')
          ? null
          : resolve(link.pathSegments.join('/'));
      if (image == null) {
        if (strictImages) throw FormatException('Не найдено изображение «$href». Выберите KMZ с изображениями внутри.');
        continue;
      }
      double edge(String name) {
        final v = double.tryParse(_text(box, name) ?? '');
        if (v == null) throw FormatException('LatLonBox without <$name>');
        return v;
      }

      List<List<double>>? corners;
      if (quad != null) {
        final entries = (_text(quad, 'coordinates') ?? '')
            .split(RegExp(r'\s+'))
            .map((pair) => pair.split(','))
            .toList();
        if (entries.length != 4 || entries.any((e) => e.length < 2)) throw const FormatException('Неверный LatLonQuad');
        corners = [
          for (final pair in entries.reversed) [double.parse(pair[0]), double.parse(pair[1])],
        ];
      }
      final bounds = corners == null
          ? MapBounds(northLat: edge('north'), southLat: edge('south'), westLon: edge('west'), eastLon: edge('east'))
          : MapBounds(
              northLat: corners.map((e) => e[1]).reduce((a, b) => a > b ? a : b),
              southLat: corners.map((e) => e[1]).reduce((a, b) => a < b ? a : b),
              westLon: corners.map((e) => e[0]).reduce((a, b) => a < b ? a : b),
              eastLon: corners.map((e) => e[0]).reduce((a, b) => a > b ? a : b),
            );
      if (!bounds.isValid || bounds.isEmpty) throw FormatException('Неверные границы карты $bounds');
      out.add(
        KmlOverlayDescriptor(
          name: _text(overlay, 'name') ?? p.basenameWithoutExtension(href),
          imagePath: image,
          bounds: bounds,
          rotation: double.tryParse(_text(box, 'rotation') ?? '') ?? 0,
          drawOrder: int.tryParse(_text(overlay, 'drawOrder') ?? ''),
          corners: corners,
        ),
      );
    }
    return out;
  }

  static String? _local(String dir, String href) {
    final path = p.normalize(p.join(p.absolute(dir), href));
    final file = File(path);
    if (!p.isWithin(p.absolute(dir), path) || !file.existsSync()) return null;
    final parent = Directory(dir).resolveSymbolicLinksSync();
    final target = file.resolveSymbolicLinksSync();
    return p.isWithin(parent, target) ? path : null;
  }

  static XmlElement? _child(XmlElement? e, String name) =>
      e?.childElements.where((c) => c.localName == name).firstOrNull;

  static String? _text(XmlElement? e, String name) {
    final t = _child(e, name)?.innerText.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
