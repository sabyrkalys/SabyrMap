import 'dart:convert';
import 'dart:typed_data';

import 'package:app/landmarks/import_export/formats/format_support.dart';
import 'package:app/landmarks/import_export/import/import_options.dart';
import 'package:app/landmarks/import_export/import/import_document.dart';
import 'package:app/landmarks/import_export/registry/import_adapter.dart';
import 'package:app/landmarks/import_export/utils/xml_utils.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'kml_serializer.dart';

/// Разбор KML и KMZ (ZIP с `doc.kml`).
///
/// - `Point` → путевая точка;
/// - `LineString` → трек из одного сегмента;
/// - `Polygon` / `LinearRing` → область;
/// - `MultiGeometry` делится по видам. Decision: точки — отдельные путевые
///   точки; линии — один трек, по сегменту на линию; многоугольники —
///   одна область, по многоугольнику на каждый. Так трек из нескольких
///   сегментов возвращается тем же, каким был выгружен.
///
/// Стили — частично: цвет линии (или значка) → `color`, ссылка значка →
/// `icon`.
class KmlParser {
  const KmlParser();

  List<LandmarkObject> parse(Uint8List bytes, ImportOptions options, {WarningSink? onWarning}) =>
      parseDocument(bytes, options, onWarning: onWarning).objects;

  ImportDocument parseDocument(Uint8List bytes, ImportOptions options, {WarningSink? onWarning}) {
    final archive = isZip(bytes) ? _decodeKmz(bytes) : null;
    final document = archive == null ? null : _archiveDocument(archive);
    final doc = XmlUtils.parseBytes(document == null ? bytes : _readEntry(document), charset: options.charset);
    if (doc.rootElement.localName != 'kml') {
      throw FormatException('Not a KML file: root is <${doc.rootElement.localName}>');
    }
    final styles = _styles(doc);
    final objects = <LandmarkObject>[];
    var ordinal = 0;
    List<LandmarkTreeEntry> walk(XmlElement container, int depth) {
      if (depth > 64) throw const FormatException('Слишком много уровней вложенности KML');
      final entries = <LandmarkTreeEntry>[];
      for (final child in container.childElements) {
        switch (child.localName) {
          case 'Document':
          case 'Folder':
            entries.add(
              LandmarkTreeFolder(
                name: XmlUtils.childText(child, 'name'),
                description: XmlUtils.childText(child, 'description'),
                children: walk(child, depth + 1),
              ),
            );
          case 'Placemark':
            final i = ordinal++;
            try {
              for (final object in _placemark(
                child,
                styles,
                options,
                onWarning,
                archive: archive,
                document: document?.name,
              )) {
                entries.add(LandmarkTreeItem(objects.length));
                objects.add(object);
              }
            } on FormatException catch (e) {
              onWarning?.call('Placemark $i: ${e.message}, skipped');
            }
        }
      }
      return entries;
    }

    final root = doc.rootElement;
    final groups = root.childElements.where((e) => const {'Document', 'Folder', 'Placemark'}.contains(e.localName));
    final container = groups.length == 1 && groups.single.localName == 'Document' ? groups.single : root;
    final tree = LandmarkTreeFolder(
      name: XmlUtils.childText(container, 'name'),
      description: XmlUtils.childText(container, 'description'),
      children: walk(container, 0),
    );
    final icons = <String, Uint8List>{};
    if (archive != null && document != null) {
      var total = 0;
      for (final icon in objects.map((object) => object.userMetadata.iconId).whereType<String>().toSet()) {
        final content = _readAttachment(
          archive,
          document.name,
          icon,
          const {'.svg', '.png', '.jpg', '.jpeg'},
          maxBytes: 512 * 1024,
          onError: (_) => onWarning?.call('Значок из KMZ пропущен'),
        );
        if (content != null) {
          total += content.length;
          if (total > 16 * 1024 * 1024) {
            onWarning?.call('Превышен допустимый объём значков KMZ');
            break;
          }
          icons[icon] = content;
        }
      }
    }
    return ImportDocument(objects, tree: tree, icons: icons);
  }

  /// ZIP по сигнатуре `PK\x03\x04`.
  static bool isZip(Uint8List bytes) =>
      bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4B && bytes[2] == 0x03 && bytes[3] == 0x04;

  /// `doc.kml` из KMZ (или первый `.kml` в архиве).
  static Uint8List kmlFromKmz(Uint8List bytes) => _readEntry(_archiveDocument(_decodeKmz(bytes)));

  static Archive _decodeKmz(Uint8List bytes) {
    try {
      return ZipDecoder().decodeBytes(bytes);
    } on Object catch (e) {
      throw FormatException('Invalid KMZ archive: $e');
    }
  }

  static ArchiveFile _archiveDocument(Archive archive) {
    final file =
        archive.findFile('doc.kml') ??
        archive.files.where((f) => f.isFile && f.name.toLowerCase().endsWith('.kml')).firstOrNull;
    if (file == null) throw const FormatException('KMZ archive has no .kml file');
    return file;
  }

  static Uint8List _readEntry(ArchiveFile entry, {int maxBytes = 32 * 1024 * 1024}) {
    if (entry.isSymbolicLink || entry.size > maxBytes) {
      throw const FormatException('Запись KMZ слишком велика или повреждена');
    }
    try {
      return entry.content;
    } on Exception {
      throw const FormatException('Не удалось распаковать запись KMZ');
    }
  }

  List<LandmarkObject> _placemark(
    XmlElement placemark,
    Map<String, _Style> styles,
    ImportOptions options,
    WarningSink? onWarning, {
    Archive? archive,
    String? document,
  }) {
    final style = _styleOf(placemark, styles);
    final description = XmlUtils.childText(placemark, 'description');
    final extended = XmlUtils.child(placemark, 'ExtendedData');
    final data = {
      if (extended != null)
        for (final entry in XmlUtils.children(extended, 'Data'))
          if (entry.getAttribute('name') case final name?)
            name: XmlUtils.childText(entry, 'value') ?? entry.innerText.trim(),
    };
    final stamp = XmlUtils.child(placemark, 'TimeStamp');
    final time = stamp == null ? null : FormatSupport.parseIsoTime(XmlUtils.childText(stamp, 'when'));
    final extra = {
      for (final entry in data.entries)
        if (entry.value.isNotEmpty &&
            !const {
              KmlSerializer.photoField,
              KmlSerializer.audioField,
              'sabyrmap_description',
              'wptPhotos',
            }.contains(entry.key))
          entry.key: entry.value,
    };
    final metadata =
        FormatSupport.metadata(
          name: XmlUtils.childText(placemark, 'name'),
          description: data.containsKey(KmlSerializer.photoField) ? data['sabyrmap_description'] : description,
          color: style?.color,
          icon: style?.icon,
        ).withEntries({
          if (time != null) LandmarkMetadata.createdAtKey: time,
          if (extra.isNotEmpty) 'kml_properties': jsonEncode(extra),
        });
    final points = <LandmarkLocation>[];
    final lines = <List<LandmarkLocation>>[];
    final polygons = <AreaPolygon>[];
    void collect(XmlElement geometry) {
      switch (geometry.localName) {
        case 'Point':
          points.addAll(_coordinates(geometry, options).take(1));
        case 'LineString':
          lines.add(_coordinates(geometry, options));
        case 'LinearRing':
          polygons.add(AreaPolygon(outline: FormatSupport.openRing(_coordinates(geometry, options))));
        case 'Polygon':
          polygons.add(_polygon(geometry, options));
        case 'MultiGeometry':
          geometry.childElements.forEach(collect);
        default:
          onWarning?.call('Unsupported KML geometry <${geometry.localName}> skipped');
      }
    }

    for (final child in placemark.childElements) {
      if (const {'Point', 'LineString', 'LinearRing', 'Polygon', 'MultiGeometry'}.contains(child.localName)) {
        collect(child);
      }
    }
    if (points.isEmpty && lines.isEmpty && polygons.isEmpty) throw const FormatException('no geometry');
    final attachments = <String, Object>{};
    if (points.isNotEmpty && archive != null && document != null) {
      Uint8List? photo;
      final photoSources = [
        data[KmlSerializer.photoField],
        data['wptPhotos'],
        for (final match in _imageTag.allMatches(description ?? '')) match.group(2),
      ];
      for (final source in photoSources.whereType<String>()) {
        photo = _readAttachment(
          archive,
          document,
          source,
          const {'.jpg', '.jpeg', '.png'},
          maxBytes: 12 * 1024 * 1024,
          onError: (message) => onWarning?.call('Фотография из KMZ пропущена: $message'),
        );
        if (photo != null) break;
      }
      final audio = _readAttachment(
        archive,
        document,
        data[KmlSerializer.audioField],
        const {'.m4a'},
        maxBytes: 16 * 1024 * 1024,
        onError: (message) => onWarning?.call('Аудиозапись из KMZ пропущена: $message'),
      );
      if (photo != null) attachments[LandmarkMetadata.waypointPhotoKey] = photo;
      if (audio != null) attachments[LandmarkMetadata.waypointAudioKey] = audio;
    }
    final waypointMetadata = attachments.isEmpty ? metadata : metadata.withEntries(attachments);
    return [
      for (final point in points) WaypointObject(location: point, userMetadata: waypointMetadata),
      if (lines.isNotEmpty)
        TrackObject(
          userMetadata: metadata,
          segments: [for (final l in lines) TrackSegment(locations: l)],
        ),
      if (polygons.isNotEmpty) AreaObject(userMetadata: metadata, polygons: polygons),
    ];
  }

  static Uint8List? _readAttachment(
    Archive archive,
    String document,
    String? source,
    Set<String> extensions, {
    required int maxBytes,
    required WarningSink onError,
  }) {
    if (source == null) return null;
    try {
      final uri = Uri.tryParse(source);
      if (uri == null || uri.hasScheme || uri.hasAuthority || uri.path.startsWith('/')) return null;
      final resolved = p.posix.normalize(p.posix.join(p.posix.dirname(document), Uri.decodeComponent(uri.path)));
      if (p.posix.isAbsolute(resolved) || resolved.startsWith('../')) return null;
      if (!extensions.contains(p.posix.extension(resolved).toLowerCase())) return null;
      final entry = archive.findFile(resolved);
      if (entry == null || !entry.isFile || entry.size == 0) return null;
      return _readEntry(entry, maxBytes: maxBytes);
    } on FormatException catch (error) {
      onError(error.message);
      return null;
    }
  }

  static final _imageTag = RegExp(r'''<img\b[^>]*\bsrc\s*=\s*(["'])(.*?)\1''', caseSensitive: false);

  AreaPolygon _polygon(XmlElement polygon, ImportOptions options) {
    List<LandmarkLocation> ring(XmlElement boundary) {
      final linear = XmlUtils.child(boundary, 'LinearRing');
      return linear == null ? const [] : FormatSupport.openRing(_coordinates(linear, options));
    }

    final outer = XmlUtils.child(polygon, 'outerBoundaryIs');
    if (outer == null) throw const FormatException('Polygon without outerBoundaryIs');
    return AreaPolygon(
      outline: ring(outer),
      holes: [for (final inner in XmlUtils.children(polygon, 'innerBoundaryIs')) ring(inner)],
    );
  }

  /// `lon,lat[,alt]` через пробелы.
  static List<LandmarkLocation> _coordinates(XmlElement geometry, ImportOptions options) {
    final text = XmlUtils.childText(geometry, 'coordinates');
    if (text == null) throw FormatException('<${geometry.localName}> without coordinates');
    return [
      for (final tuple in text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty))
        () {
          final parts = tuple.split(',');
          final lon = parts.isNotEmpty ? double.tryParse(parts[0]) : null;
          final lat = parts.length > 1 ? double.tryParse(parts[1]) : null;
          if (lon == null || lat == null) throw FormatException('Invalid coordinates "$tuple"');
          return FormatSupport.location(
            lat,
            lon,
            elevation: parts.length > 2 ? double.tryParse(parts[2]) : null,
            options: options,
          );
        }(),
    ];
  }

  /// Стили документа по id (`Style` и `StyleMap` → его `normal`).
  static Map<String, _Style> _styles(XmlDocument doc) {
    final styles = <String, _Style>{
      for (final s in XmlUtils.descendants(doc, 'Style'))
        if (s.getAttribute('id') case final id?) id: _Style.of(s),
    };
    for (final map in XmlUtils.descendants(doc, 'StyleMap')) {
      final id = map.getAttribute('id');
      if (id == null) continue;
      for (final pair in XmlUtils.children(map, 'Pair')) {
        if (XmlUtils.childText(pair, 'key') != 'normal') continue;
        final url = XmlUtils.childText(pair, 'styleUrl')?.replaceFirst('#', '');
        final inline = XmlUtils.child(pair, 'Style');
        final style = inline != null ? _Style.of(inline) : styles[url];
        if (style != null) styles[id] = style;
      }
    }
    return styles;
  }

  static _Style? _styleOf(XmlElement placemark, Map<String, _Style> styles) {
    final inline = XmlUtils.child(placemark, 'Style');
    if (inline != null) return _Style.of(inline);
    final url = XmlUtils.childText(placemark, 'styleUrl');
    return url == null ? null : styles[url.replaceFirst('#', '')];
  }

  /// KML-цвет `aabbggrr` → ARGB.
  static int? kmlColorToArgb(String? text) {
    final hex = text?.trim();
    if (hex == null || !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(hex)) return null;
    final a = hex.substring(0, 2);
    final b = hex.substring(2, 4);
    final g = hex.substring(4, 6);
    final r = hex.substring(6, 8);
    return int.parse('$a$r$g$b', radix: 16);
  }
}

class _Style {
  const _Style(this.color, this.icon);

  /// Цвет линии, иначе цвет значка; ссылка значка.
  factory _Style.of(XmlElement style) {
    final line = XmlUtils.child(style, 'LineStyle');
    final icon = XmlUtils.child(style, 'IconStyle');
    final color =
        KmlParser.kmlColorToArgb(line == null ? null : XmlUtils.childText(line, 'color')) ??
        KmlParser.kmlColorToArgb(icon == null ? null : XmlUtils.childText(icon, 'color'));
    final iconElement = icon == null ? null : XmlUtils.child(icon, 'Icon');
    return _Style(color, iconElement == null ? null : XmlUtils.childText(iconElement, 'href'));
  }

  final int? color;
  final String? icon;
}
