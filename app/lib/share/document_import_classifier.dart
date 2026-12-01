import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../landmarks/import_export/formats/geojson/geojson_parser.dart';
import '../landmarks/import_export/formats/kml/kml_parser.dart';
import '../landmarks/import_export/registry/format_registry.dart';
import '../landmarks/import_export/utils/charset_detector.dart';
import '../landmarks/import_export/utils/xml_utils.dart';
import '../landmarks/models/landmark_type.dart';
import '../map/transfer/map_file_transfer.dart';
import '../maps/overlays/kml_overlay_parser.dart';

enum ImportDestination { maps, landmarks }

class DocumentImportClassifier {
  const DocumentImportClassifier(this.formats);

  final FormatRegistry formats;
  static const landmarkLimit = 64 * 1024 * 1024;

  bool supportsLandmark(String name) {
    final extension = p.extension(name);
    return LandmarkType.fromExtension(extension) != null || formats.byExtension(extension)?.canImport == true;
  }

  bool supportsFilename(String name) => MapFileTransfer.supportsFilename(name) || supportsLandmark(name);

  /// Keeps the existing size limits for maps and for documents of landmarks.
  int? sizeLimit(String name) {
    final extension = p.extension(name).toLowerCase();
    if (extension == '.kmz') return KmlOverlayParser.maxArchiveBytes;
    return supportsLandmark(name) ? landmarkLimit : null;
  }

  Future<ImportDestination> classify(String path, String name) async {
    final map = MapFileTransfer.supportsFilename(name);
    final landmark = supportsLandmark(name);
    if (!map && !landmark) throw const FormatException('Формат файла не поддерживается');
    if (!map) return ImportDestination.landmarks;
    if (!landmark) return ImportDestination.maps;

    final extension = MapFileTransfer.extensionOf(name);
    final limit = sizeLimit(name)!;
    return Isolate.run(() => _classifySharedFormat(path, extension, limit));
  }
}

Future<ImportDestination> _classifySharedFormat(String path, String extension, int limit) async {
  final file = File(path);
  if (await file.length() > limit) throw const FormatException('Файл слишком большой для импорта');
  final bytes = await file.readAsBytes();
  if (extension == '.json') {
    final data = jsonDecode(CharsetDetector.decode(bytes));
    if (MapFileTransfer.isMapLibreStyle(data)) return ImportDestination.maps;
    if (GeoJsonParser.isDocument(data)) return ImportDestination.landmarks;
    throw const FormatException('JSON не похож на стиль MapLibre или данные GeoJSON');
  }

  final xml = XmlUtils.parseBytes(KmlParser.isZip(bytes) ? KmlParser.kmlFromKmz(bytes) : bytes);
  if (xml.rootElement.localName != 'kml') throw const FormatException('Файл не похож на документ KML');
  if (XmlUtils.descendants(xml, 'GroundOverlay').isNotEmpty) return ImportDestination.maps;
  if (XmlUtils.descendants(xml, 'Placemark').isNotEmpty) return ImportDestination.landmarks;
  throw const FormatException('В файле нет меток или привязанных изображений');
}
