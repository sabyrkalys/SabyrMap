import 'dart:convert';
import 'dart:typed_data';

import '../../models/landmark_file.dart';
import '../import/import_options.dart';
import '../import/import_options_schema.dart';
import '../registry/format_capability.dart';
import '../registry/format_descriptor.dart';
import '../registry/import_adapter.dart';
import '../utils/charset_detector.dart';
import '../utils/xml_utils.dart';
import 'format_support.dart';

/// Форматы навигаторов, содержащие путевые точки и треки.
enum NavigationTextFormat {
  loc('LOC', FormatCapability.importWaypoint),
  wpt('OziExplorer WPT', FormatCapability.importWaypoint),
  plt('OziExplorer PLT', FormatCapability.importTrack),
  igc('IGC', FormatCapability.importTrack);

  const NavigationTextFormat(this.label, this.capability);

  final String label;
  final FormatCapability capability;

  FormatDescriptor descriptor() => FormatDescriptor(
    id: name,
    displayName: label,
    extensions: [name],
    capabilities: {capability, FormatCapability.multiObjectPerFile},
    importAdapter: NavigationTextImport(this),
  );
}

class NavigationTextImport extends ImportAdapter {
  const NavigationTextImport(this.format);

  final NavigationTextFormat format;

  @override
  String get formatId => format.name;

  @override
  ImportOptionsSchema get optionsSchema => const ImportOptionsSchema();

  @override
  Future<List<LandmarkObject>> parse(Uint8List bytes, ImportOptions options, {WarningSink? onWarning}) async {
    final warn = onWarning ?? (_) {};
    if (format == NavigationTextFormat.loc) return _loc(bytes, options, warn);
    final lines = const LineSplitter().convert(CharsetDetector.decode(bytes, charset: options.charset));
    return switch (format) {
      NavigationTextFormat.wpt => _ozi(lines, options, warn, track: false),
      NavigationTextFormat.plt => _ozi(lines, options, warn, track: true),
      NavigationTextFormat.igc => _igc(lines, options, warn),
      NavigationTextFormat.loc => const [],
    };
  }

  static double _number(String? input) {
    final value = double.tryParse(input?.trim() ?? '');
    if (value == null || !value.isFinite) throw const FormatException('Некорректное число');
    return value;
  }

  List<LandmarkObject> _loc(Uint8List bytes, ImportOptions options, WarningSink warn) {
    final root = XmlUtils.parseBytes(bytes, charset: options.charset).rootElement;
    if (root.localName != 'loc') throw const FormatException('Ожидается файл Geocaching LOC');
    final result = <WaypointObject>[];
    for (final (index, item) in XmlUtils.children(root, 'waypoint').indexed) {
      final coord = XmlUtils.child(item, 'coord');
      final name = XmlUtils.child(item, 'name');
      try {
        result.add(
          WaypointObject(
            location: FormatSupport.location(
              _number(coord?.getAttribute('lat')),
              _number(coord?.getAttribute('lon')),
              options: options,
            ),
            userMetadata: FormatSupport.metadata(
              name: XmlUtils.childText(item, 'name'),
              comment: name?.getAttribute('id'),
            ),
          ),
        );
      } on FormatException {
        warn('LOC: пропущена точка ${index + 1} с неверными координатами');
      }
    }
    return result;
  }

  List<LandmarkObject> _ozi(List<String> lines, ImportOptions options, WarningSink warn, {required bool track}) {
    final version = track ? 'OziExplorer Track Point File' : 'OziExplorer Waypoint File';
    final headerLength = track ? 6 : 4;
    if (lines.length < headerLength || !lines.first.trim().startsWith(version)) {
      throw FormatException('Ожидается файл ${format.label}');
    }
    final datum = lines[1].split(',').first.trim().toUpperCase().replaceAll(' ', '');
    if (!const {'WGS84', 'WGS1984'}.contains(datum)) {
      throw FormatException('Система координат OziExplorer «${lines[1].trim()}» не поддерживается. Требуется WGS84.');
    }
    final tracks = <List<LandmarkLocation>>[];
    final waypoints = <WaypointObject>[];
    for (final (index, line) in lines.skip(headerLength).indexed) {
      if (line.trim().isEmpty) continue;
      final cells = line.split(',');
      String? cell(int i) => i < cells.length ? cells[i].trim() : null;
      try {
        final feet = double.tryParse(cell(track ? 3 : 14) ?? '');
        final days = double.tryParse(cell(4) ?? '');
        final location = FormatSupport.location(
          _number(cell(track ? 0 : 2)),
          _number(cell(track ? 1 : 3)),
          elevation: feet == null || !feet.isFinite || feet == -777 ? null : feet * .3048,
          timeMs: days != null && days.isFinite && days > 0 && days < 2958466
              ? DateTime.utc(1899, 12, 30).millisecondsSinceEpoch + (days * Duration.millisecondsPerDay).round()
              : null,
          options: options,
        );
        if (track) {
          if (tracks.isEmpty || cell(2) == '1') tracks.add([]);
          tracks.last.add(location);
        } else {
          waypoints.add(
            WaypointObject(
              location: location,
              userMetadata: FormatSupport.metadata(name: cell(1), description: cell(10)),
            ),
          );
        }
      } on FormatException {
        warn('${format.label}: пропущена строка ${index + headerLength + 1}');
      }
    }
    if (!track) return waypoints;
    if (tracks.isEmpty) return const [];
    final header = lines[4].split(',');
    final name = header.length > 3 ? header[3] : null;
    final color = header.length > 2 ? int.tryParse(header[2]) : null;
    final argb = color == null || color < 0
        ? null
        : 0xFF000000 | ((color & 0xFF) << 16) | (color & 0xFF00) | ((color >> 16) & 0xFF);
    return [
      TrackObject(
        userMetadata: FormatSupport.metadata(name: name, color: argb),
        segments: [for (final locations in tracks) TrackSegment(locations: locations)],
      ),
    ];
  }

  static final _igcDate = RegExp(r'^H.DTE(?:DATE:)?\s*(\d{2})(\d{2})(\d{2})');
  static final _fix = RegExp(r'^B(\d{6})(\d{2})(\d{5})([NS])(\d{3})(\d{5})([EW])([AV])(-\d{4}|\d{5})(-\d{4}|\d{5})');

  List<LandmarkObject> _igc(List<String> lines, ImportOptions options, WarningSink warn) {
    if (lines.isEmpty || !lines.first.trim().startsWith('A')) throw const FormatException('Ожидается файл IGC');
    final dateMatch = lines.map(_igcDate.firstMatch).whereType<RegExpMatch>().firstOrNull;
    DateTime? day;
    if (dateMatch != null) {
      final year = int.parse(dateMatch[3]!);
      day = DateTime.utc((year < 80 ? 2000 : 1900) + year, int.parse(dateMatch[2]!), int.parse(dateMatch[1]!));
      if (day.day != int.parse(dateMatch[1]!) || day.month != int.parse(dateMatch[2]!)) day = null;
    }
    if (day == null) warn('IGC: отсутствует дата полёта, время точек не сохранено');
    final points = <LandmarkLocation>[];
    int? lastSeconds;
    for (final (index, line) in lines.indexed) {
      if (!line.startsWith('B')) continue;
      final fix = _fix.firstMatch(line);
      if (fix == null) {
        warn('IGC: неверная запись фиксации в строке ${index + 1}');
        continue;
      }
      if (fix[8] != 'A') continue;
      final time = fix[1]!;
      final hours = int.parse(time.substring(0, 2));
      final minutes = int.parse(time.substring(2, 4));
      final seconds = int.parse(time.substring(4, 6));
      if (hours > 23 || minutes > 59 || seconds > 59) continue;
      final timeOfDay = hours * 3600 + minutes * 60 + seconds;
      if (day != null && lastSeconds != null && lastSeconds - timeOfDay > 12 * 3600) {
        day = day.add(const Duration(days: 1));
      }
      lastSeconds = timeOfDay;
      try {
        final north = int.parse(fix[3]!);
        final east = int.parse(fix[6]!);
        if (north >= 60000 || east >= 60000) throw const FormatException('Некорректные минуты координат');
        final lat = (int.parse(fix[2]!) + north / 60000) * (fix[4] == 'N' ? 1 : -1);
        final lon = (int.parse(fix[5]!) + east / 60000) * (fix[7] == 'E' ? 1 : -1);
        points.add(
          FormatSupport.location(
            lat,
            lon,
            elevation: double.parse(fix[10]!),
            timeMs: day?.add(Duration(seconds: timeOfDay)).millisecondsSinceEpoch,
            options: options,
          ),
        );
      } on FormatException {
        warn('IGC: неверные координаты в строке ${index + 1}');
      }
    }
    return points.isEmpty
        ? const []
        : [
            TrackObject(segments: [TrackSegment(locations: points)]),
          ];
  }
}
