import 'dart:typed_data';

import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/export/export_options_schema.dart';
import 'package:app/landmarks/import_export/import/import_options.dart';
import 'package:app/landmarks/import_export/import/import_document.dart';
import 'package:app/landmarks/import_export/import/import_options_schema.dart';
import 'package:app/landmarks/import_export/registry/export_adapter.dart';
import 'package:app/landmarks/import_export/registry/format_capability.dart';
import 'package:app/landmarks/import_export/registry/format_descriptor.dart';
import 'package:app/landmarks/import_export/registry/import_adapter.dart';
import 'package:app/landmarks/models/landmark_file.dart';

import 'kml_parser.dart';
import 'kml_serializer.dart';

typedef KmlIconReader = Future<Uint8List?> Function(String reference);

/// Импорт KML/KMZ.
class KmlImportAdapter extends ImportAdapter {
  const KmlImportAdapter();

  @override
  String get formatId => KmlAdapter.id;

  @override
  ImportOptionsSchema get optionsSchema => const ImportOptionsSchema(
    fields: [
      ImportOptionField(
        id: 'elevationSource',
        label: 'Высоты',
        type: OptionFieldType.enumeration,
        defaultValue: 'wgs84',
        values: ['none', 'wgs84', 'egm96'],
      ),
    ],
  );

  @override
  Future<List<LandmarkObject>> parse(
    Uint8List bytes,
    ImportOptions options, {
    WarningSink? onWarning,
  }) async => const KmlParser().parse(bytes, options, onWarning: onWarning);

  @override
  Future<ImportDocument> parseDocument(
    Uint8List bytes,
    ImportOptions options, {
    WarningSink? onWarning,
  }) async =>
      const KmlParser().parseDocument(bytes, options, onWarning: onWarning);
}

/// Экспорт KML/KMZ.
class KmlExportAdapter extends ExportAdapter {
  const KmlExportAdapter({this.readIcon});

  final KmlIconReader? readIcon;

  @override
  String get formatId => KmlAdapter.id;

  @override
  ExportOptionsSchema get optionsSchema => const ExportOptionsSchema(
    fields: [
      ExportOptionField(
        id: KmlSerializer.asKmz,
        label: 'KMZ',
        type: OptionFieldType.boolean,
        defaultValue: false,
      ),
      ExportOptionField(
        id: KmlSerializer.embedPictures,
        label: 'Вложить картинки (KMZ)',
        type: OptionFieldType.boolean,
        defaultValue: false,
      ),
      ExportOptionField(
        id: 'includeSegments',
        label: 'Сегменты трека',
        type: OptionFieldType.boolean,
        defaultValue: true,
      ),
      ExportOptionField(
        id: 'includeWaypoints',
        label: 'Точки трека',
        type: OptionFieldType.boolean,
        defaultValue: true,
      ),
    ],
  );

  @override
  Future<Uint8List> serialize(
    List<LandmarkObject> objects,
    ExportOptions options, {
    WarningSink? onWarning,
  }) async {
    final icons = <String, Uint8List>{};
    final references = {
      for (final object in objects)
        for (final item in [
          object,
          ...switch (object) {
            SetObject(:final waypoints) ||
            RouteObject(:final waypoints) ||
            TrackObject(:final waypoints) => waypoints,
            _ => const <LandmarkObject>[],
          },
        ])
          if (item.userMetadata.userIcon case final String reference) reference,
    };
    for (final reference in references) {
      if (!options.extra(KmlSerializer.asKmz, false)) {
        onWarning?.call(
          'Для передачи пользовательского значка используйте KMZ.',
        );
        continue;
      }
      try {
        final bytes = await readIcon?.call(reference);
        if (bytes == null || bytes.isEmpty || bytes.length > 512 * 1024) {
          onWarning?.call('Не удалось вложить пользовательский значок в KMZ.');
        } else {
          icons[reference] = bytes;
        }
      } on Exception {
        onWarning?.call('Не удалось вложить пользовательский значок в KMZ.');
      }
    }
    return const KmlSerializer().serialize(
      objects,
      options,
      onWarning: onWarning,
      icons: icons,
    );
  }

  @override
  String extensionFor(ExportOptions options) =>
      options.extra(KmlSerializer.asKmz, false) ? 'kmz' : 'kml';
}

/// Формат KML/KMZ в реестре.
abstract final class KmlAdapter {
  static const String id = 'kml';

  static FormatDescriptor descriptor({KmlIconReader? readIcon}) =>
      FormatDescriptor(
        id: id,
        displayName: 'KML / KMZ',
        extensions: const ['kml', 'kmz'],
        capabilities: const {
          FormatCapability.importWaypoint,
          FormatCapability.importRoute,
          FormatCapability.importTrack,
          FormatCapability.importArea,
          FormatCapability.exportWaypoint,
          FormatCapability.exportSet,
          FormatCapability.exportRoute,
          FormatCapability.exportTrack,
          FormatCapability.exportArea,
          FormatCapability.hasOptions,
          FormatCapability.supportsStyle,
          FormatCapability.supportsAttachments,
          FormatCapability.multiObjectPerFile,
        },
        importAdapter: const KmlImportAdapter(),
        exportAdapter: KmlExportAdapter(readIcon: readIcon),
      );
}
