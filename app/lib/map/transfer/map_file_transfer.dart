import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../landmarks/repository/file_naming.dart';
import '../../maps/on_demand/aqx_map_sources.dart';
import '../../maps/file_maps/map_bounds.dart';
import '../../maps/overlays/kml_overlay_descriptor.dart';
import '../../maps/overlays/kml_overlay_parser.dart';
import '../models/map_models.dart';
import '../orthophoto/orthophoto_extent.dart';
import 'mbtiles_candidate.dart';

class InstalledMapFile {
  const InstalledMapFile(this.source, this.path, this.size, this.bounds);

  final MapSource source;
  final String path;
  final int size;

  /// West, south, east, north.
  final List<double>? bounds;
}

abstract final class MapFileTransfer {
  static const extensions = ['mbtiles', 'aqx', 'kmz', 'kml', 'json'];
  static const manifestFilename = 'map-transfer.json';
  static const _sourceFolder = 'source';
  static const installedPrefix = 'import-';
  static const stagingPrefix = '.map-import-';
  static const _definitionLimit = 4 * 1024 * 1024;
  static const _mbtiles = MethodChannel('sabyrmap/mbtiles');

  static bool supportsFilename(String filename) => _supportedExtension(filename) != null;

  static String extensionOf(String filename) => _supportedExtension(filename) ??
      (throw const FormatException('Выберите растровый MBTiles, AQX, KML, KMZ или стиль MapLibre JSON'));

  static String? _supportedExtension(String filename) {
    if (MbtilesCandidate.normalizedName(filename) != null) return '.mbtiles';
    final extension = p.extension(filename).toLowerCase();
    return extension.isNotEmpty && extensions.contains(extension.substring(1)) ? extension : null;
  }

  static bool isMapLibreStyle(Object? data) =>
      data is Map<String, dynamic> && data['version'] == 8 && data['layers'] is List && data['sources'] is Map;

  static Future<({MbtilesExtent extent, int tileSize})> inspectMbtiles(String path) async {
    if (!await MbtilesCandidate.hasSqliteHeader(File(path))) {
      throw const FormatException('Выбранный файл не является картой формата MBTiles');
    }
    final info = await _mbtiles.invokeMapMethod<Object?, Object?>('inspectRaster', {'path': path});
    final extent = MbtilesExtent.fromMap(info);
    if (extent == null ||
        extent.south >= extent.north ||
        extent.west >= extent.east ||
        extent.south < -90 ||
        extent.north > 90 ||
        extent.west < -180 ||
        extent.east > 180) {
      throw const FormatException('В MBTiles нет растровых тайлов с корректными координатами');
    }
    return (extent: extent, tileSize: info!['tileSize'] as int);
  }

  static Future<List<InstalledMapFile>> install({
    required String mapsDirectory,
    required String path,
    required String displayFilename,
    String? originalPath,
    bool temporary = false,
  }) async {
    final extension = extensionOf(displayFilename);
    final input = File(path);
    final root = Directory(mapsDirectory);
    await root.create(recursive: true);
    final staging = await root.createTemp(stagingPrefix);
    final normalizedName = MbtilesCandidate.normalizedName(displayFilename) ?? displayFilename;
    final title = p.basenameWithoutExtension(normalizedName);
    final stem = FileNaming.exportBasename(title);
    final original = '$stem$extension';
    final exchange = extension == '.kml' ? '$stem.kmz' : original;
    final bounds = <List<double>?>[];
    late final List<MapSource> sources;

    try {
      final sourceFolder = await Directory(p.join(staging.path, _sourceFolder)).create();
      switch (extension) {
        case '.mbtiles':
          final (:extent, :tileSize) = await inspectMbtiles(path);
          bounds.add([extent.west, extent.south, extent.east, extent.north]);
          sources = [
            MapSource(
              id: '0',
              name: title,
              format: TileFormat.raster,
              storageMode: StorageMode.offlineRegion,
              tileSize: tileSize,
              minZoom: extent.minZoom,
              maxZoom: extent.maxZoom,
              canBeOverlay: true,
            ),
          ];
        case '.aqx':
          sources = aqxMapSources(await _readDefinition(input));
        case '.json':
          final style = jsonDecode(await _readDefinition(input));
          if (!isMapLibreStyle(style)) {
            throw const FormatException('Файл не похож на стиль MapLibre версии 8');
          }
          sources = [
            MapSource(id: '0', name: title, format: TileFormat.vector, storageMode: StorageMode.offlineRegion),
          ];
        case '.kmz':
        case '.kml':
          final destination = staging.path;
          final document = originalPath ?? path;
          final createKmz = extension == '.kml' ? p.join(sourceFolder.path, exchange) : null;
          final fromKmz = extension == '.kmz';
          final overlays = await Isolate.run(() => _prepareOverlays(path, document, destination, createKmz, fromKmz));
          sources = [
            for (var i = 0; i < overlays.length; i++)
              MapSource(
                id: '$i',
                name: overlays[i].name,
                format: TileFormat.raster,
                storageMode: StorageMode.offlineRegion,
                canBeOverlay: true,
                extraParams: const {'overlayOnly': 'true'},
                image: MapImage(path: p.basename(overlays[i].imagePath), corners: _corners(overlays[i])),
              ),
          ];
          bounds.addAll(sources.map((s) => _boundsOf(s.image!.corners)));
      }

      if (extension != '.kml') {
        final target = p.join(sourceFolder.path, original);
        if (temporary) {
          try {
            await input.rename(target);
          } on FileSystemException {
            await input.copy(target);
          }
        } else {
          await input.copy(target);
        }
      }
      final manifest = {
        'version': 1,
        'file': exchange,
        'layers': [
          for (var i = 0; i < sources.length; i++) {...sources[i].toJson(), if (i < bounds.length) 'bounds': bounds[i]},
        ],
      };
      await File(p.join(staging.path, manifestFilename)).writeAsString(jsonEncode(manifest), flush: true);
      final suffix = p.basename(staging.path).substring(stagingPrefix.length);
      final installed = await staging.rename(p.join(root.path, '$installedPrefix${stem}_$suffix'));
      return await read(installed.path);
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  /// Installs the calibrated picture through the same KMZ pipeline as imported overlays.
  static Future<InstalledMapFile> installPicture({
    required String mapsDirectory,
    required String name,
    required Uint8List png,
    required List<List<double>> corners,
  }) async {
    final scratch = await Directory.systemTemp.createTemp('sabyr-picture-');
    try {
      final image = await File(p.join(scratch.path, 'picture.png')).writeAsBytes(png);
      final [west, south, east, north] = _boundsOf(corners);
      final kmz = p.join(scratch.path, 'picture.kmz');
      await _packKmz(kmz, scratch, [
        KmlOverlayDescriptor(
          name: name,
          imagePath: image.path,
          bounds: MapBounds(westLon: west, southLat: south, eastLon: east, northLat: north),
          corners: corners,
        ),
      ]);
      return (await install(
        mapsDirectory: mapsDirectory,
        path: kmz,
        displayFilename: '$name.kmz',
        temporary: true,
      )).single;
    } finally {
      await scratch.delete(recursive: true);
    }
  }

  static Future<String> _readDefinition(File file) async {
    if (await file.length() > _definitionLimit) throw const FormatException('Файл настроек карты превышает 4 МБ');
    return file.readAsString();
  }

  static Future<List<InstalledMapFile>> read(String directory) async {
    final manifest = File(p.join(directory, manifestFilename));
    if (!await manifest.exists()) return const [];
    final data = jsonDecode(await _readDefinition(manifest)) as Map<String, dynamic>;
    if (data['version'] != 1) return const [];
    final path = _inside(p.join(directory, _sourceFolder), data['file'] as String);
    final length = await File(path).length();
    final ext = p.extension(path).toLowerCase();
    final style = ext == '.json' ? await _readDefinition(File(path)) : null;
    final files = <InstalledMapFile>[];
    for (final raw in (data['layers'] as List).cast<Map<String, dynamic>>()) {
      final id = 'local-${p.basename(directory)}-${raw['id']}';
      final image = raw['image'] as Map<String, dynamic>?;
      final source = MapSource.fromJson({
        ...raw,
        'id': id,
        if (ext == '.mbtiles') 'tileUrlTemplate': 'mbtiles://$path',
        if (style != null) 'styleUrl': style,
        if (image != null) 'image': {...image, 'path': _inside(directory, image['path'] as String)},
      });
      final bounds = (raw['bounds'] as List?)?.map((n) => (n as num).toDouble()).toList();
      files.add(InstalledMapFile(source, path, length, bounds));
    }
    return files;
  }

  static String _inside(String directory, String filename) {
    if (filename.isEmpty || p.basename(filename) != filename || filename == '.' || filename == '..') {
      throw const FormatException('Неверное имя файла карты');
    }
    return p.join(directory, filename);
  }
}

Future<List<KmlOverlayDescriptor>> _prepareOverlays(
  String path,
  String originalPath,
  String destination,
  String? kmzPath,
  bool fromKmz,
) async {
  final scratch = await Directory(destination).createTemp('unpack-');
  try {
    final entries = await KmlOverlayParser(
      tempRoot: scratch,
      strictImages: true,
    ).parse(path, imageDirectory: p.dirname(originalPath), expectZip: fromKmz);
    if (entries.isEmpty) throw const FormatException('В файле нет привязанных изображений GroundOverlay');
    final sorted = entries.asMap().entries.toList()
      ..sort((a, b) {
        final order = (a.value.drawOrder ?? 0).compareTo(b.value.drawOrder ?? 0);
        return order == 0 ? a.key.compareTo(b.key) : order;
      });
    final overlays = <KmlOverlayDescriptor>[];
    var total = 0;
    for (final entry in sorted) {
      final overlay = entry.value;
      final file = File(overlay.imagePath);
      final size = await file.length();
      total += size;
      if (size > KmlOverlayParser.maxImageBytes || total > KmlOverlayParser.maxArchiveBytes) {
        throw const FormatException('Изображения наложений превышают допустимый размер');
      }
      final bytes = await file.readAsBytes();
      final decoder = img.findDecoderForData(bytes);
      final extension = switch (decoder) {
        img.PngDecoder() => '.png',
        img.JpegDecoder() => '.jpg',
        img.GifDecoder() => '.gif',
        _ => throw FormatException('Изображение «${overlay.name}» должно быть PNG, JPEG или GIF'),
      };
      final info = decoder!.startDecode(bytes);
      if (info == null ||
          info.width < 1 ||
          info.height < 1 ||
          info.width > 8192 ||
          info.height > 8192 ||
          info.width * info.height > 32 * 1024 * 1024) {
        throw FormatException('Неверный размер изображения «${overlay.name}»');
      }
      final corners = _corners(overlay);
      if (corners.any((c) => c[0].abs() > 180 || c[1].abs() > 85.051129 || !c[0].isFinite || !c[1].isFinite)) {
        throw FormatException('Наложение «${overlay.name}» выходит за границы карты');
      }
      final out = await file.copy(p.join(destination, 'layer_${overlays.length}$extension'));
      overlays.add(
        KmlOverlayDescriptor(
          name: overlay.name,
          imagePath: out.path,
          bounds: overlay.bounds,
          rotation: overlay.rotation,
          drawOrder: overlay.drawOrder,
          corners: overlay.corners,
        ),
      );
    }
    if (kmzPath != null) await _packKmz(kmzPath, scratch, overlays);
    return overlays;
  } finally {
    await scratch.delete(recursive: true);
  }
}

Future<void> _packKmz(String path, Directory scratch, List<KmlOverlayDescriptor> overlays) async {
  final xml = XmlBuilder();
  xml.processing('xml', 'version="1.0" encoding="UTF-8"');
  xml.element(
    'kml',
    namespaceUris: {'': 'http://www.opengis.net/kml/2.2'},
    nest: () {
      xml.element(
        'Document',
        nest: () {
          for (final overlay in overlays) {
            xml.element(
              'GroundOverlay',
              nest: () {
                xml.element('name', nest: overlay.name);
                xml.element('drawOrder', nest: overlay.drawOrder ?? 0);
                xml.element('Icon', nest: () => xml.element('href', nest: p.basename(overlay.imagePath)));
                if (overlay.corners case final corners?) {
                  xml.element(
                    'gx:LatLonQuad',
                    namespaceUris: {'gx': 'http://www.google.com/kml/ext/2.2'},
                    nest: () {
                      xml.element('coordinates', nest: corners.reversed.map((c) => '${c[0]},${c[1]}').join(' '));
                    },
                  );
                } else {
                  xml.element(
                    'LatLonBox',
                    nest: () {
                      for (final edge in {...overlay.bounds.toJson(), 'rotation': overlay.rotation}.entries) {
                        xml.element(edge.key, nest: edge.value);
                      }
                    },
                  );
                }
              },
            );
          }
        },
      );
    },
  );
  final doc = await File(p.join(scratch.path, 'doc.kml')).writeAsString(xml.buildDocument().toXmlString());
  final zip = ZipFileEncoder()..create(path);
  try {
    await zip.addFile(doc, 'doc.kml');
    for (final overlay in overlays) {
      await zip.addFile(File(overlay.imagePath), p.basename(overlay.imagePath));
    }
  } finally {
    await zip.close();
  }
}

List<List<double>> _corners(KmlOverlayDescriptor overlay) {
  if (overlay.corners case final corners?) return corners;
  final bounds = overlay.bounds;
  final corners = [
    [bounds.westLon, bounds.northLat],
    [bounds.eastLon, bounds.northLat],
    [bounds.eastLon, bounds.southLat],
    [bounds.westLon, bounds.southLat],
  ];
  if (overlay.rotation == 0) return corners;
  // Rotate in the map's projected plane so the image keeps its aspect.
  const rad = math.pi / 180;
  double mercator(double lat) => math.log(math.tan(math.pi / 4 + lat * rad / 2));
  final x = (bounds.westLon + bounds.eastLon) / 2 * rad;
  final y = (mercator(bounds.northLat) + mercator(bounds.southLat)) / 2;
  final angle = overlay.rotation * rad;
  return [
    for (final point in corners)
      [
        (x + (point[0] * rad - x) * math.cos(angle) - (mercator(point[1]) - y) * math.sin(angle)) / rad,
        (2 *
                    math.atan(
                      math.exp(y + (point[0] * rad - x) * math.sin(angle) + (mercator(point[1]) - y) * math.cos(angle)),
                    ) -
                math.pi / 2) /
            rad,
      ],
  ];
}

List<double> _boundsOf(List<List<double>> corners) => [
  corners.map((c) => c[0]).reduce(math.min),
  corners.map((c) => c[1]).reduce(math.min),
  corners.map((c) => c[0]).reduce(math.max),
  corners.map((c) => c[1]).reduce(math.max),
];
