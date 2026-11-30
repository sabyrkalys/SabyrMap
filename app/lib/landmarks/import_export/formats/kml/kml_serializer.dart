import 'dart:convert';
import 'dart:typed_data';

import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/formats/format_support.dart';
import 'package:app/landmarks/import_export/registry/import_adapter.dart';
import 'package:app/landmarks/import_export/utils/xml_utils.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

/// Запись KML 2.2 (или KMZ — ZIP с `doc.kml`).
class KmlSerializer {
  const KmlSerializer();

  /// Опция: KMZ вместо KML.
  static const String asKmz = 'asKmz';

  /// Опция: вложить картинки в KMZ.
  static const String embedPictures = 'embedPictures';
  static const String pictureWidth = 'pictureWidth';
  static const String photoField = 'sabyrmap_photo';
  static const String audioField = 'sabyrmap_audio';

  Uint8List serialize(
    List<LandmarkObject> objects,
    ExportOptions options, {
    WarningSink? onWarning,
    Map<String, Uint8List> icons = const {},
  }) {
    final asArchive = options.extra(asKmz, false);
    final archive = Archive();
    final iconNames = <String, String>{};
    String? iconHref(LandmarkMetadata metadata) {
      final reference = metadata.userIcon;
      if (reference == null) return metadata.iconId;
      final bytes = icons[reference];
      if (!asArchive || bytes == null) return reference;
      return iconNames.putIfAbsent(reference, () {
        final name = 'icons/icon-${iconNames.length + 1}${p.posix.extension(reference).toLowerCase()}';
        archive.addFile(ArchiveFile.bytes(name, bytes));
        return name;
      });
    }

    String? addPhoto(WaypointObject waypoint) {
      final original = waypoint.userMetadata.waypointPhoto;
      if (!asArchive || !options.extra(embedPictures, false) || original == null) return null;
      var bytes = original;
      final maxWidth = options.extra(pictureWidth, 0);
      if (maxWidth > 0) {
        try {
          final decoded = image.decodeImage(bytes);
          if (decoded == null) throw const FormatException('Invalid image');
          final upright = image.bakeOrientation(decoded);
          final maxHeight = (maxWidth * 9 / 16).round();
          final width = upright.width >= upright.height ? maxWidth : maxHeight;
          final height = upright.width >= upright.height ? maxHeight : maxWidth;
          if (upright.width > width || upright.height > height) {
            final resized = upright.width / width >= upright.height / height
                ? image.copyResize(upright, width: width, interpolation: image.Interpolation.average)
                : image.copyResize(upright, height: height, interpolation: image.Interpolation.average);
            bytes = image.encodeJpg(resized, quality: 88);
          }
        } on Exception {
          onWarning?.call('Не удалось уменьшить фотографию. Сохранён исходный размер.');
        }
      }
      final name = 'pictures/${archive.length + 1}.jpg';
      archive.addFile(ArchiveFile.bytes(name, bytes));
      return name;
    }

    String? addAudio(WaypointObject waypoint) {
      final bytes = waypoint.userMetadata.waypointAudio;
      if (!asArchive || bytes == null || bytes.isEmpty) return null;
      final name = 'audio/${archive.length + 1}.m4a';
      archive.addFile(ArchiveFile.bytes(name, bytes));
      return name;
    }

    final b = XmlBuilder()..processing('xml', 'version="1.0" encoding="UTF-8"');
    void waypoint(WaypointObject point) => _placemark(
      b,
      point.userMetadata,
      () => _point(b, point.location),
      photo: addPhoto(point),
      audio: addAudio(point),
      icon: iconHref(point.userMetadata),
    );
    b.element(
      'kml',
      attributes: {'xmlns': 'http://www.opengis.net/kml/2.2'},
      nest: () => b.element(
        'Document',
        nest: () {
          for (final o in objects) {
            switch (o) {
              case WaypointObject():
                waypoint(o);
              case SetObject():
                b.element(
                  'Folder',
                  nest: () {
                    if (o.userMetadata.name case final name?) b.element('name', nest: name);
                    o.waypoints.forEach(waypoint);
                  },
                );
              case RouteObject():
                _placemark(
                  b,
                  o.userMetadata,
                  () => _line(b, [for (final w in o.waypoints) w.location]),
                  icon: iconHref(o.userMetadata),
                );
              case TrackObject():
                final lines = options.includeSegments
                    ? [for (final s in o.segments) s.locations]
                    : [
                        [for (final s in o.segments) ...s.locations],
                      ];
                _placemark(b, o.userMetadata, () => _multi(b, lines, _line), icon: iconHref(o.userMetadata));
                if (options.includeWaypoints) {
                  for (final w in o.waypoints) {
                    waypoint(w);
                  }
                }
              case AreaObject():
                _placemark(b, o.userMetadata, () => _multi(b, o.polygons, _polygon), icon: iconHref(o.userMetadata));
              default:
                onWarning?.call('KML export does not support ${o.type.extension} objects; skipped');
            }
          }
        },
      ),
    );
    final kml = XmlUtils.serialize(b.buildDocument());
    if (!asArchive) return kml;
    final result = Archive()..addFile(ArchiveFile.bytes('doc.kml', kml));
    for (final file in archive.files) {
      result.addFile(file);
    }
    return ZipEncoder().encodeBytes(result);
  }

  static void _placemark(
    XmlBuilder b,
    LandmarkMetadata m,
    void Function() geometry, {
    String? photo,
    String? audio,
    String? icon,
  }) {
    final iconReference = icon ?? m.iconId;
    b.element(
      'Placemark',
      nest: () {
        if (m.name != null) b.element('name', nest: m.name);
        final text = m.description ?? m.comment;
        if (photo != null) {
          final description = const HtmlEscape().convert(text ?? '').replaceAll('\n', '<br>');
          b.element('description', nest: () => b.cdata('$description<br><img src="$photo">'));
        } else if (text != null) {
          b.element('description', nest: text);
        }
        if (m.colorValue != null || iconReference != null) {
          b.element(
            'Style',
            nest: () {
              if (m.colorValue != null || iconReference != null) {
                b.element(
                  'IconStyle',
                  nest: () {
                    if (m.colorValue != null) b.element('color', nest: argbToKmlColor(m.colorValue!));
                    if (iconReference != null) b.element('Icon', nest: () => b.element('href', nest: iconReference));
                  },
                );
              }
              if (m.colorValue != null) {
                b.element('LineStyle', nest: () => b.element('color', nest: argbToKmlColor(m.colorValue!)));
              }
            },
          );
        }
        if (photo != null || audio != null) {
          b.element(
            'ExtendedData',
            nest: () {
              for (final (field, attachment) in [(photoField, photo), (audioField, audio)]) {
                if (attachment == null) continue;
                b.element(
                  'Data',
                  attributes: {'name': field},
                  nest: () => b.element('value', nest: attachment),
                );
              }
              if (photo != null && text != null) {
                b.element(
                  'Data',
                  attributes: {'name': 'sabyrmap_description'},
                  nest: () => b.element('value', nest: text),
                );
              }
            },
          );
        }
        geometry();
      },
    );
  }

  /// Несколько геометрий — в MultiGeometry, одна — как есть.
  static void _multi<T>(XmlBuilder b, List<T> items, void Function(XmlBuilder, T) write) {
    if (items.length == 1) {
      write(b, items.single);
    } else {
      b.element(
        'MultiGeometry',
        nest: () {
          for (final item in items) {
            write(b, item);
          }
        },
      );
    }
  }

  static void _point(XmlBuilder b, LandmarkLocation l) =>
      b.element('Point', nest: () => b.element('coordinates', nest: _tuple(l)));

  static void _line(XmlBuilder b, List<LandmarkLocation> locations) =>
      b.element('LineString', nest: () => b.element('coordinates', nest: locations.map(_tuple).join(' ')));

  static void _polygon(XmlBuilder b, AreaPolygon polygon) {
    void ring(String boundary, List<LandmarkLocation> points) => b.element(
      boundary,
      nest: () => b.element(
        'LinearRing',
        nest: () => b.element('coordinates', nest: [...points, ?points.firstOrNull].map(_tuple).join(' ')),
      ),
    );
    b.element(
      'Polygon',
      nest: () {
        ring('outerBoundaryIs', polygon.outline);
        for (final hole in polygon.holes) {
          ring('innerBoundaryIs', hole);
        }
      },
    );
  }

  static String _tuple(LandmarkLocation l) {
    final ele = FormatSupport.elevationOf(l);
    return [_n(l.longitude), _n(l.latitude), if (ele != null) _n(ele)].join(',');
  }

  static String _n(double v) {
    final s = v.toStringAsFixed(7);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// ARGB → KML-цвет `aabbggrr`.
  static String argbToKmlColor(int argb) {
    final hex = FormatSupport.hexColor(argb).toLowerCase();
    final a = hex.substring(0, 2);
    final r = hex.substring(2, 4);
    final g = hex.substring(4, 6);
    final bl = hex.substring(6, 8);
    return '$a$bl$g$r';
  }
}
