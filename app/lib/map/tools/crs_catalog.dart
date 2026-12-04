import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:proj4dart/proj4dart.dart' as proj;

import '../../landmarks/settings/app_settings.dart';
import '../../landmarks/settings/settings_keys.dart';
import 'crs_definition.dart';

class CrsCatalogGroup {
  const CrsCatalogGroup(this.id, this.label);
  final String id, label;
}

enum CrsImportFailure { invalid, unsupported, network, storage }

class CrsImportException implements Exception {
  const CrsImportException(this.reason);
  final CrsImportFailure reason;
}

typedef FetchCrsDescription = Future<String> Function(String authority, String code);

/// The packaged catalog is immutable. Only descriptions explicitly imported
/// by the user live in AppSettings; deleting them never modifies bundled data.
class CrsCatalog extends ChangeNotifier {
  CrsCatalog.fromJson(Map<String, dynamic> data, {AppSettings? settings, FetchCrsDescription? fetch})
    : _settings = settings,
      _fetch = fetch ?? _fetchDescription,
      groups = List.unmodifiable(
        (data['groups'] as List).map((g) => CrsCatalogGroup(g['id'] as String, g['label'] as String)),
      ),
      entries = Map.unmodifiable({
        for (final row in data['entries'] as List)
          (row['id'] as String): CrsDefinition.fromJson(Map<String, dynamic>.from(row)),
      }) {
    try {
      final saved = settings?.getString(SettingsKeys.customCoordinateSystems);
      if (saved != null) {
        final values = jsonDecode(saved);
        if (values is List) {
          for (final value in values) {
            try {
              final item = CrsDefinition.fromJson(Map<String, dynamic>.from(value));
              item.validate();
              if (!entries.containsKey(item.id) || !_isListed(item)) _imported[item.id] = item;
            } catch (_) {
              /* A damaged item must not hide valid imports. */
            }
          }
        }
      }
    } catch (_) {
      /* Keep malformed preferences untouched until an explicit edit. */
    }
  }

  static Future<Map<String, dynamic>>? _bundled;
  static Map<String, dynamic>? _data;
  static Future<CrsCatalog> load({AppSettings? settings, FetchCrsDescription? fetch}) async {
    final data = _data ??= await (_bundled ??= rootBundle
        .loadString('assets/crs/catalog.json')
        .then((text) => jsonDecode(text) as Map<String, dynamic>));
    return CrsCatalog.fromJson(data, settings: settings, fetch: fetch);
  }

  final AppSettings? _settings;
  final FetchCrsDescription _fetch;
  final List<CrsCatalogGroup> groups;
  final Map<String, CrsDefinition> entries;
  final Map<String, CrsDefinition> _imported = {};
  List<CrsDefinition> get imported => List.unmodifiable(_imported.values);

  bool _isListed(CrsDefinition item) =>
      const {'EPSG:4326', 'EPSG:3857', 'EPSG:3395'}.contains(item.id) ||
      item.groups.any((id) => id == 'utm' || id == 'polar' || groups.any((g) => g.id == id));

  CrsDefinition? byId(String id) =>
      _imported[id] ??
      _imported[id.toUpperCase()] ??
      entries[id.toUpperCase()] ??
      switch (id.toUpperCase()) {
        'EPSG:4326' => CrsDefinition(
          id: 'EPSG:4326',
          name: 'WGS 84',
          definition: '+proj=longlat +datum=WGS84 +no_defs',
          geographic: true,
          axes: 'ne',
          unit: 'degree',
          datum: 'WGS84',
        ),
        'EPSG:3857' => CrsDefinition(
          id: 'EPSG:3857',
          name: 'Pseudo-Mercator',
          definition:
              '+proj=merc +a=6378137 +b=6378137 +lat_ts=0 +lon_0=0 +x_0=0 +y_0=0 +k=1 +units=m +nadgrids=@null +no_defs',
          datum: 'WGS84',
        ),
        'EPSG:3395' => CrsDefinition(
          id: 'EPSG:3395',
          name: 'World Mercator',
          definition: '+proj=merc +datum=WGS84 +units=m +no_defs',
          datum: 'WGS84',
        ),
        _ => null,
      };

  List<CrsDefinition> inGroup(String id) => entries.values.where((e) => e.groups.contains(id)).toList()
    ..sort((a, b) {
      final names = id == 'utm'
          ? int.parse(a.id.split(':').last).compareTo(int.parse(b.id.split(':').last))
          : a.name.compareTo(b.name);
      return names == 0 ? a.id.compareTo(b.id) : names;
    });

  Future<CrsDefinition> importDescription(String input) async {
    final text = input.trim();
    if (text.isEmpty || text.length > 131072) throw const CrsImportException(CrsImportFailure.invalid);
    final identifier = RegExp(r'^(?:(EPSG|ESRI|SR-ORG)\s*:\s*)?(\d{1,8})$', caseSensitive: false).firstMatch(text);
    String description = text;
    String? id;
    if (identifier != null) {
      final authority = identifier[1]?.toUpperCase() ?? 'EPSG';
      final code = identifier[2]!;
      id = '$authority:$code';
      if (byId(id) case final known?) {
        if (!known.available) throw const CrsImportException(CrsImportFailure.unsupported);
        if (known.imported || _isListed(known)) return known;
        // A bundled definition outside the reference menu must remain reachable
        // after an explicit identifier import, including after app restart.
        final item = CrsDefinition.fromJson({...known.toJson(), 'imported': true});
        return _remember(item);
      }
      try {
        description = await _fetch(authority, code);
      } catch (_) {
        throw const CrsImportException(CrsImportFailure.network);
      }
    }
    CrsDefinition item;
    try {
      item = _parseDescription(description, id: id);
      item.validate();
    } catch (_) {
      throw const CrsImportException(CrsImportFailure.unsupported);
    }
    return _remember(item);
  }

  Future<CrsDefinition> _remember(CrsDefinition item) async {
    final updated = {..._imported, item.id: item};
    await _save(updated);
    _imported.addAll(updated);
    notifyListeners();
    return item;
  }

  Future<void> removeImported(Set<String> ids) async {
    final updated = Map.of(_imported)..removeWhere((id, _) => ids.contains(id));
    await _save(updated);
    _imported
      ..clear()
      ..addAll(updated);
    notifyListeners();
  }

  Future<void> _save(Map<String, CrsDefinition> entries) async {
    try {
      await _settings?.setString(
        SettingsKeys.customCoordinateSystems,
        jsonEncode(entries.values.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      throw const CrsImportException(CrsImportFailure.storage);
    }
  }

  static CrsDefinition _parseDescription(String text, {String? id}) {
    final definition = text.trim();
    if (definition.isEmpty ||
        definition.length > 131072 ||
        !(definition.startsWith('+') ||
            RegExp(
              r'^(?:PROJCS|GEOGCS|PROJCRS|GEOGCRS|GEODCRS|BOUNDCRS)\s*\[',
              caseSensitive: false,
            ).hasMatch(definition))) {
      throw const FormatException('Expected PROJ or WKT');
    }
    final parsed = proj.Projection.parse(definition);
    final geographic = parsed.projName == 'longlat';
    final title =
        RegExp(r'^[A-Z_]+\s*\[\s*"([^"]+)"', caseSensitive: false).firstMatch(definition)?[1] ??
        (id ?? 'PROJ · ${parsed.projName}');
    final unitName = RegExp(r'\+units=(\S+)').firstMatch(definition)?[1];
    final wktUnits = RegExp(
      r'(?:ANGLEUNIT|LENGTHUNIT|UNIT)\s*\[\s*"([^"]+)"\s*,\s*([\d.eE+-]+)',
      caseSensitive: false,
    ).allMatches(definition).toList();
    final angularFactor = geographic && wktUnits.isNotEmpty ? double.tryParse(wktUnits.last[2]!) : null;
    final axes = parsed.axis.startsWith('ne')
        ? 'ne'
        : parsed.axis.startsWith('sw')
        ? 'sw'
        : parsed.axis.startsWith('ws')
        ? 'ws'
        : 'en';
    return CrsDefinition(
      id: id ?? 'user:${sha256.convert(utf8.encode(definition)).toString().substring(0, 20)}',
      name: title,
      definition: definition,
      geographic: geographic,
      axes: axes,
      imported: true,
      datum:
          RegExp(r'(?:GEODETICDATUM|DATUM)\s*\[\s*"([^"]+)"', caseSensitive: false).firstMatch(definition)?[1] ??
          parsed.ellps,
      unit: geographic
          ? (wktUnits.isEmpty ? 'degree' : wktUnits.last[1]!)
          : unitName ?? (wktUnits.isEmpty ? 'metre' : wktUnits.last[1]!),
      degreesPerUnit: angularFactor == null ? 1 : angularFactor * 180 / 3.141592653589793,
    );
  }

  static Future<String> _fetchDescription(String authority, String code) async {
    final uri = Uri.https('spatialreference.org', '/ref/${authority.toLowerCase()}/$code/proj4/');
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200 || response.bodyBytes.length > 131072) {
      throw const FormatException('CRS lookup failed');
    }
    return utf8.decode(response.bodyBytes);
  }
}
