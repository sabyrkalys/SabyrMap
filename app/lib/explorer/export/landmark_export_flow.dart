import 'dart:io';

import '../../auth/apex_outgoing_file.dart';
import '../../auth/apex_send_sheet.dart';
import '../../l10n/app_localizations.dart';

import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/export/export_options_schema.dart';
import 'package:app/landmarks/import_export/export/export_service.dart';
import 'package:app/landmarks/import_export/export/export_request.dart';
import 'package:app/landmarks/import_export/export/export_result.dart';
import 'package:app/landmarks/import_export/formats/csv/csv_adapter.dart';
import 'package:app/landmarks/import_export/formats/csv/csv_serializer.dart';
import 'package:app/landmarks/import_export/formats/dxf/dxf_export_adapter.dart';
import 'package:app/landmarks/import_export/formats/gpx/gpx_adapter.dart';
import 'package:app/landmarks/import_export/formats/kml/kml_adapter.dart';
import 'package:app/landmarks/import_export/formats/kml/kml_serializer.dart';
import 'package:app/landmarks/import_export/registry/format_capability.dart';
import 'package:app/landmarks/import_export/registry/format_descriptor.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/landmark_services_provider.dart';
import '../../share/landmark_documents.dart';
import '../item_menu/item_actions.dart';
import '../landmark_file_dialog.dart';
import '../sheet_menu.dart';

typedef _ExportChoice = ({FormatDescriptor format, String id, String name, String detail});

abstract final class LandmarkExportFlow {
  static const String unsupported = 'Формат не поддерживает содержимое файла';
  static const _pictureSizeKey = 'landmark_export_picture_width';
  static const _pictureSizes = {
    0: 'Исходный размер',
    3840: '4K (3840 × 2160)',
    1920: 'Full HD (1920 × 1080)',
    1280: 'HD (1280 × 720)',
    960: '960 × 540',
    640: '640 × 360',
    480: '480 × 270',
  };

  static Future<ExportResult?> start(BuildContext context, String path) => startMany(context, [path]);

  static Future<ExportResult?> startMany(BuildContext context, List<String> paths, {String? name}) async {
    if (paths.isEmpty) return null;
    final services = ProviderScope.containerOf(context, listen: false).read(landmarkServicesProvider);
    final messenger = ScaffoldMessenger.of(context);
    void say(String message) {
      if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
    }

    try {
      final files = <String, LandmarkFile>{};
      final entries = <String, LandmarkFile>{};
      for (final path in paths.toSet()) {
        final parent = LandmarkItem.fileOf(path);
        final file = files[parent] ??= await services.repository.load(parent);
        if (parent == path) {
          entries[path] = file;
        } else if (!paths.contains(parent)) {
          final index = LandmarkItem.nestedIndexOf(path);
          if (file.content case LdkFileObject(
            :final objects,
          ) when index != null && index >= 0 && index < objects.length) {
            entries[path] = LandmarkFile.of(objects[index]);
          }
        }
      }

      if (!context.mounted) return null;
      final objects = entries.values.expand(ExportService.objectsOf).toList();
      final choices = _choices(services.formatRegistry.exporters, objects);
      if (choices.isEmpty) {
        say(unsupported);
        return null;
      }

      final choice = await _pick(context, choices, services);
      if (choice == null || !context.mounted) return null;
      final format = choice.format;
      var options = await services.exportService.defaultOptions(format);
      if (!context.mounted) return null;
      if (choice.id == CsvAdapter.id) {
        final configured = await ExportOptionsSheet.show(context, format, options);
        if (configured == null || !context.mounted) return null;
        options = configured;
      } else if (choice.id == 'kmz') {
        options = options.copyWith(
          extras: {
            ...options.extras,
            KmlSerializer.asKmz: true,
            KmlSerializer.embedPictures: true,
            KmlSerializer.pictureWidth: _pictureWidth(services),
          },
        );
      }

      final first = entries.entries.first;
      var base = name ?? ItemActions.displayName(first.value, first.key);
      if (services.formatRegistry.byExtension(p.extension(base)) != null) base = p.basenameWithoutExtension(base);
      if (choice.id == DxfExportAdapter.id) base = '$base (WGS84)';
      final chooseLocation = Platform.isAndroid ? await _pickDestination(context) : false;
      if (chooseLocation == null || !context.mounted) return null;
      final result = await _save(services, objects, format, options, base, chooseLocation: chooseLocation);
      if (result == null || !context.mounted) return result;
      if (!result.success) {
        say(result.errorMessage ?? 'Экспорт не удался');
        return result;
      }
      await _showResult(context, services, result);
      return result;
    } on Exception catch (error) {
      say('Не удалось экспортировать файл: $error');
      return null;
    }
  }

  static Future<ExportResult?> _save(
    LandmarkServices services,
    List<LandmarkObject> objects,
    FormatDescriptor format,
    ExportOptions options,
    String name, {
    required bool chooseLocation,
  }) async {
    final staging = Platform.isAndroid ? await Directory.systemTemp.createTemp('landmark-export-') : null;
    try {
      final result = await services.exportService.export(
        ExportRequest(
          objects: objects,
          format: format,
          options: options,
          targetFolder: staging?.path ?? services.paths.exportedLandmarks,
          preferredFilename: staging == null ? name : _datedExportName(name, DateTime.now()),
        ),
      );
      if (staging == null || !result.success) return result;
      final published = await LandmarkDocuments.exportLandmarks(result.filePath!, chooseLocation: chooseLocation);
      if (published == null) return null;
      return ExportResult(
        success: true,
        filePath: published.path,
        contentUri: published.uri,
        sizeBytes: result.sizeBytes,
        exportedCount: result.exportedCount,
        warnings: result.warnings,
      );
    } finally {
      try {
        await staging?.delete(recursive: true);
      } on FileSystemException {
        // Android can reclaim its temporary files after publication.
      }
    }
  }

  static String _datedExportName(String name, DateTime now) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${name}_${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}';
  }

  static Future<bool?> _pickDestination(BuildContext context) => showLandmarkFileDialog<bool>(
    context,
    (dialog) => LandmarkFileDialog(
      key: const Key('ldk_export_destination'),
      title: 'Сохранить',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('ldk_export_quick'),
            title: const Text('Быстрый экспорт'),
            onTap: () => Navigator.pop(dialog, false),
          ),
          ListTile(
            key: const Key('ldk_export_choose_location'),
            title: const Text('Сохранить в…'),
            onTap: () => Navigator.pop(dialog, true),
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена'))],
    ),
  );

  static List<_ExportChoice> _choices(List<FormatDescriptor> formats, List<LandmarkObject> objects) {
    final exportable = objects.map((o) => FormatCapability.exportOf(o.type)).whereType<FormatCapability>().toSet();
    return [
      for (final format in formats)
        if (exportable.any(format.supports) && (format.id != CsvAdapter.id || exportable.length == 1)) ...[
          (
            format: format,
            id: format.id,
            name: format.id == KmlAdapter.id ? 'KML' : format.displayName,
            detail: switch (format.id) {
              GpxAdapter.id => 'Точки, наборы точек, маршруты и треки',
              KmlAdapter.id || DxfExportAdapter.id => 'Точки, наборы точек, линии и области',
              CsvAdapter.id => 'Таблица координат',
              _ => format.extensions.join(', '),
            },
          ),
          if (format.id == KmlAdapter.id)
            (format: format, id: 'kmz', name: 'KMZ', detail: 'Метки и фотографии в архиве'),
        ],
    ];
  }

  static Future<_ExportChoice?> _pick(BuildContext context, List<_ExportChoice> choices, LandmarkServices services) =>
      showLandmarkFileDialog<_ExportChoice>(
        context,
        (dialog) => LandmarkFileDialog(
          key: const Key('ldk_export_formats'),
          title: 'Экспортировать как',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in choices)
                ListTile(
                  key: Key('ldk_export_format_${choice.id}'),
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: (MediaQuery.sizeOf(dialog).shortestSide * .088).clamp(kMinInteractiveDimension, 72),
                  leading: const Icon(Icons.insert_drive_file_outlined),
                  title: Text(choice.name),
                  subtitle: Text(choice.detail),
                  onTap: () => Navigator.pop(dialog, choice),
                ),
            ],
          ),
          actions: [
            if (choices.any((choice) => choice.id == 'kmz'))
              TextButton(
                key: const Key('ldk_export_options_button'),
                onPressed: () => _showPictureOptions(dialog, services),
                child: const Text('Опции'),
              ),
            TextButton(
              key: const Key('ldk_export_cancel'),
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Отмена'),
            ),
          ],
        ),
      );

  static int _pictureWidth(LandmarkServices services) {
    final saved = int.tryParse(services.settings.getString(_pictureSizeKey) ?? '');
    return _pictureSizes.containsKey(saved) ? saved! : 0;
  }

  static Future<void> _showPictureOptions(BuildContext context, LandmarkServices services) async {
    var width = _pictureWidth(services);
    final selected = await showLandmarkFileDialog<int>(
      context,
      (dialog) => StatefulBuilder(
        builder: (context, setState) => LandmarkFileDialog(
          key: const Key('ldk_export_photo_options'),
          title: 'Опции',
          content: DropdownButtonFormField<int>(
            decoration: const InputDecoration(labelText: 'Размер фотографий в KMZ'),
            isExpanded: true,
            initialValue: _pictureSizes.containsKey(width) ? width : 0,
            items: [
              for (final entry in _pictureSizes.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => width = value ?? 0),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog, width), child: const Text('OK'))],
        ),
      ),
    );
    if (selected != null) await services.settings.setString(_pictureSizeKey, selected.toString());
  }

  static Future<void> _showResult(BuildContext context, LandmarkServices services, ExportResult result) async {
    final messenger = ScaffoldMessenger.of(context);
    final path = result.filePath!;
    final size = result.sizeBytes;
    await showLandmarkFileDialog<void>(
      context,
      (dialog) => LandmarkFileDialog(
        key: const Key('ldk_export_result'),
        title: 'Экспортировать как…',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Данные успешно сохранены.'),
            const SizedBox(height: 8),
            SelectableText(path),
            if (size != null) Text('$size Б'),
            if (result.warnings.isNotEmpty) Text(result.warnings.take(3).join('\n')),
          ],
        ),
        actions: [
          if (ApexOutgoingFile.supports(path))
            TextButton(
              key: const Key('ldk_export_send_apex'),
              onPressed: () => showApexSendSheet(context, path: path, contentUri: result.contentUri),
              child: Text((AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).apexSendTitle),
            ),
          TextButton(
            key: const Key('ldk_export_share'),
            onPressed: () async {
              String? message;
              if (result.contentUri case final uri?) {
                try {
                  await LandmarkDocuments.shareDocument(path, uri);
                } on PlatformException catch (e) {
                  message = e.message ?? 'Не удалось отправить файл';
                }
              } else {
                message = await ItemActions.share(services, path);
              }
              if (message != null && context.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
            },
            child: const Text('Поделиться'),
          ),
          TextButton(
            key: const Key('ldk_export_open'),
            onPressed: () async {
              try {
                await LandmarkDocuments.open(path, contentUri: result.contentUri);
              } on PlatformException {
                if (context.mounted) {
                  messenger.showSnackBar(const SnackBar(content: Text('Нет приложения для открытия файла')));
                }
              } on MissingPluginException {
                if (context.mounted) {
                  messenger.showSnackBar(const SnackBar(content: Text('Открытие файлов доступно на Android')));
                }
              }
            },
            child: const Text('Открыть'),
          ),
          TextButton(key: const Key('ldk_export_ok'), onPressed: () => Navigator.pop(dialog), child: const Text('OK')),
        ],
      ),
    );
  }
}

/// Дополнительные параметры текстового экспорта.
class ExportOptionsSheet extends StatefulWidget {
  const ExportOptionsSheet({super.key, required this.format, required this.defaults});

  final FormatDescriptor format;
  final ExportOptions defaults;

  /// Опции или null («ОТМЕНА»).
  static Future<ExportOptions?> show(BuildContext context, FormatDescriptor format, ExportOptions defaults) async {
    final fields = format.exportAdapter?.optionsSchema.fields ?? const [];
    if (fields.isEmpty) return defaults;
    return showModalBottomSheet<ExportOptions>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ExportOptionsSheet(format: format, defaults: defaults),
    );
  }

  @override
  State<ExportOptionsSheet> createState() => _ExportOptionsSheetState();
}

class _ExportOptionsSheetState extends State<ExportOptionsSheet> {
  late final Map<String, Object?> _values = {
    ...widget.defaults.extras,
    'includeWaypoints': widget.defaults.includeWaypoints,
    'includeSegments': widget.defaults.includeSegments,
  };

  ExportOptions _result() => widget.defaults.copyWith(
    includeWaypoints: _values['includeWaypoints'] as bool? ?? true,
    includeSegments: _values['includeSegments'] as bool? ?? true,
    extras: Map.unmodifiable(_values),
  );

  Widget _field(ExportOptionField field) {
    final key = Key('ldk_export_option_${field.id}');
    switch (field.type) {
      case OptionFieldType.boolean:
        return SwitchListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          value: _values[field.id] as bool? ?? false,
          activeThumbColor: SheetMenuColors.accent,
          onChanged: (v) => setState(() => _values[field.id] = v),
        );
      case OptionFieldType.enumeration:
        final current = _values[field.id] as String?;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DropdownButtonFormField<String>(
            key: key,
            initialValue: field.values.contains(current) ? current : null,
            decoration: InputDecoration(labelText: field.label),
            items: [for (final v in field.values) DropdownMenuItem(value: v, child: Text(v))],
            onChanged: (v) => setState(() => _values[field.id] = v),
          ),
        );
      case OptionFieldType.string:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TextFormField(
            key: key,
            initialValue: switch (_values[field.id]) {
              final List<Object?> items => items.join(', '),
              final String value => value,
              _ => '',
            },
            decoration: InputDecoration(labelText: field.label),
            onChanged: (v) => _values[field.id] = field.id == CsvSerializer.columns
                ? v.split(',').map((item) => item.trim()).toList()
                : v,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.format.exportAdapter?.optionsSchema.fields ?? const <ExportOptionField>[];
    return SheetMenu(
      key: const Key('ldk_export_options'),
      title: widget.format.displayName,
      children: [
        for (final field in fields) _field(field),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const Key('ldk_export_options_cancel'),
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(foregroundColor: SheetMenuColors.accent),
                child: const Text('ОТМЕНА', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
              ),
              TextButton(
                key: const Key('ldk_export_options_next'),
                onPressed: () => Navigator.pop(context, _result()),
                style: TextButton.styleFrom(foregroundColor: SheetMenuColors.accent),
                child: const Text('СОХРАНИТЬ', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
