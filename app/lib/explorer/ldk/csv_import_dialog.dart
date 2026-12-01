import 'dart:typed_data';

import 'package:app/landmarks/import_export/formats/csv/csv_parser.dart';
import 'package:app/landmarks/import_export/import/import_options.dart';
import 'package:app/landmarks/import_export/utils/charset_detector.dart';
import 'package:flutter/material.dart';

import '../landmark_file_dialog.dart';

class CsvImportDialog extends StatefulWidget {
  const CsvImportDialog({super.key, required this.bytes, required this.defaults});

  final Uint8List bytes;
  final ImportOptions defaults;

  @override
  State<CsvImportDialog> createState() => _CsvImportDialogState();
}

class _CsvImportDialogState extends State<CsvImportDialog> {
  static const _encodings = {
    CharsetDetector.utf8Name: 'UTF-8',
    CharsetDetector.cp1251: 'Windows-1251',
    CharsetDetector.utf16le: 'UTF-16 LE',
    CharsetDetector.utf16be: 'UTF-16 BE',
    CharsetDetector.latin1Name: 'Latin-1',
  };
  static const _delimiters = {'auto': 'Автоматически', ',': 'Запятая', ';': 'Точка с запятой', 'tab': 'Табуляция'};
  static const _types = {
    'set': 'Набор точек',
    'waypoints': 'Путевые точки',
    'route': 'Маршрут',
    'track': 'Трек',
    'area': 'Область',
  };
  static const _roles = {
    '': 'Пропустить',
    'name': 'Имя',
    'latitude': 'Широта / Y',
    'longitude': 'Долгота / X',
    'coordinates': 'Широта и долгота в одной колонке',
    'elevation': 'Высота',
    'time': 'Дата и время',
    'comment': 'Комментарий',
    'accuracy': 'Точность',
    'segment': 'Сегмент',
  };

  late String _encoding = CharsetDetector.detect(widget.bytes);
  String _delimiter = 'auto';
  String _type = 'set';
  bool _headers = true;
  List<List<String>> _rows = const [];
  final _mapping = <int, String>{};

  @override
  void initState() {
    super.initState();
    _updatePreview();
  }

  void _updatePreview() {
    _mapping.clear();
    try {
      _rows = CsvParser.preview(widget.bytes, charset: _encoding, delimiter: _delimiter);
    } on FormatException {
      _rows = const [];
    }
  }

  String _role(int index) {
    final initial = _headers
        ? CsvParser.columnRole(_rows.first[index])
        : CsvParser.defaultColumns.elementAtOrNull(index) ?? '';
    return _mapping[index] ?? (_roles.containsKey(initial) ? initial : '');
  }

  Widget _menu(String label, String selected, Map<String, String> choices, ValueChanged<String> onChange) =>
      DropdownButtonFormField<String>(
        key: ValueKey((label, selected)),
        decoration: InputDecoration(labelText: label),
        initialValue: selected,
        isExpanded: true,
        items: [
          for (final entry in choices.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) {
          if (value != null) setState(() => onChange(value));
        },
      );

  @override
  Widget build(BuildContext context) {
    final first = _rows.firstOrNull ?? const <String>[];
    final sample = _rows.elementAtOrNull(_headers ? 1 : 0) ?? const <String>[];
    final mapping = [for (var column = 0; column < first.length; column++) _role(column)];
    final usable = mapping.contains('coordinates') || (mapping.contains('latitude') && mapping.contains('longitude'));
    return LandmarkFileDialog(
      key: const Key('csv_import_options'),
      title: 'Импортировать CSV / TSV',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _menu('Кодировка', _encoding, _encodings, (value) {
            _encoding = value;
            _updatePreview();
          }),
          _menu('Тип метки', _type, _types, (value) => _type = value),
          _menu('Разделитель', _delimiter, _delimiters, (value) {
            _delimiter = value;
            _updatePreview();
          }),
          SwitchListTile(
            title: const Text('Заголовки в первой строке'),
            value: _headers,
            contentPadding: EdgeInsets.zero,
            onChanged: (enabled) => setState(() {
              _headers = enabled;
              _mapping.clear();
            }),
          ),
          for (final (index, role) in mapping.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _menu(
                    _headers ? first[index] : 'Колонка ${index + 1}',
                    role,
                    _roles,
                    (value) => _mapping[index] = value,
                  ),
                  if (sample.elementAtOrNull(index) case final value?)
                    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          if (!usable)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Укажите широту и долготу или одну колонку с обеими координатами.'),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        TextButton(
          onPressed: !usable
              ? null
              : () => Navigator.pop(
                  context,
                  widget.defaults.copyWith(
                    charset: _encoding,
                    extras: {
                      ...widget.defaults.extras,
                      CsvParser.separator: _delimiter,
                      CsvParser.headersInFirstRow: _headers,
                      CsvParser.columnMapping: mapping,
                      CsvParser.importAs: _type,
                    },
                  ),
                ),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
