import 'package:xml/xml.dart';

import '../../map/models/map_models.dart';
import 'zoom_range.dart';

/// AQX definitions whose tile grids can be rendered by MapLibre.
List<MapSource> aqxMapSources(String text) {
  final root = XmlDocument.parse(text).rootElement;
  if (root.localName != 'aqx') throw const FormatException('Нужен файл AQX');
  String? value(XmlElement element, String name) => element.getElement(name)?.innerText.trim();

  final sourceElements = root.findElements('source').toList();
  final sources = <MapSource>[];
  for (final source in sourceElements.isEmpty ? [root] : sourceElements) {
    final name = value(source, 'name') ?? value(root, 'name');
    if (name == null || name.isEmpty) throw const FormatException('В AQX отсутствует название карты');
    final levels = source.findElements('zoom-levels').toList();
    if (levels.length > 1 || source.findElements('zoom-level').isNotEmpty) {
      throw FormatException('Карта «$name» задаёт отдельные параметры для уровней масштаба');
    }
    final level = levels.firstOrNull;
    final projection = (level == null ? null : value(level, 'projection-code')) ?? value(source, 'projection-code');
    if ((projection != null && projection.toUpperCase() != 'EPSG:3857') ||
        [source, ?level].any(
          (e) => e.childElements.any(
            (tag) => const {
              'projection-resolution',
              'projection-offset-x',
              'projection-offset-y',
              'projection-factor-x',
              'projection-factor-y',
              'projection-scale-denominator',
              'header',
              'cookie',
              'referer',
              'user-agent',
              'clear-color',
            }.contains(tag.localName),
          ),
        )) {
      throw FormatException('В AQX у карты «$name» особая проекция или параметры сервера');
    }

    final server = level?.getElement('server') ?? source.getElement('server');
    final rawUrl = server?.getAttribute('url') ?? server?.innerText.trim() ?? '';
    if (server != null && server.childElements.isNotEmpty) {
      throw FormatException('В AQX у карты «$name» особые параметры сервера');
    }
    final parameters = {
      for (final element in [root, source, ?level])
        for (final param in element.findElements('param'))
          if (param.getAttribute('name') case final key?) key: param.getAttribute('value') ?? param.innerText.trim(),
    };
    final tms = rawUrl.contains(r'{$!y}');
    if (tms && rawUrl.contains(r'{$y}')) throw FormatException('В AQX у карты «$name» смешаны XYZ и TMS');
    final template = rawUrl.replaceAllMapped(
      RegExp(r'\{\$([^}]+)\}'),
      (token) => switch (token[1]!) {
        'x' => '{x}',
        'y' || '!y' => '{y}',
        'z' => '{z}',
        'q' => '{quadkey}',
        'bbox' =>
          (level == null ? null : value(level, 'bbox-crs-code')) == 'EPSG:3857'
              ? '{bbox-epsg-3857}'
              : throw FormatException('В AQX у карты «$name» неподдерживаемая проекция WMS'),
        final variable when variable.startsWith('param:') && parameters.containsKey(variable.substring(6)) =>
          parameters[variable.substring(6)]!,
        _ => throw FormatException('В AQX у карты «$name» неподдерживаемая переменная адреса ${token[0]}'),
      },
    );
    final url = Uri.tryParse(template);
    if (url == null ||
        !const ['http', 'https'].contains(url.scheme) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        !const ['{x}', '{y}', '{z}', '{quadkey}', '{bbox-epsg-3857}'].any(template.contains)) {
      throw FormatException('В AQX у карты «$name» отсутствует шаблон адреса тайлов');
    }
    final z = level?.getAttribute('z') ?? level?.innerText.trim();
    final ZoomRange range;
    if (level?.getAttribute('min') != null || level?.getAttribute('max') != null) {
      range = ZoomRange.parse('${level?.getAttribute('min') ?? '0'}-${level?.getAttribute('max') ?? '18'}');
    } else {
      range = z == null || z.isEmpty ? const ZoomRange(0, 18) : ZoomRange.parse(z);
    }
    final tileSize = int.tryParse(
      (level == null ? null : value(level, 'tiles-size')) ?? value(source, 'tile-size') ?? '256',
    );
    if (range.max > 30 || tileSize == null || !const [128, 256, 512, 1024].contains(tileSize)) {
      throw FormatException('В AQX у карты «$name» неподдерживаемый масштаб или размер тайла');
    }
    final isLayer = source.getAttribute('layer') == 'true';
    final opacity = (int.tryParse(source.getAttribute('opacity') ?? '') ?? 100).clamp(0, 100) / 100;
    sources.add(
      MapSource(
        id: sources.length.toString(),
        name: name,
        tileUrlTemplate: template,
        format: TileFormat.raster,
        storageMode: StorageMode.onlineCache,
        attribution: value(source, 'description') ?? value(root, 'description'),
        minZoom: range.min,
        maxZoom: range.max,
        tileSize: tileSize,
        tms: tms,
        canBeOverlay: true,
        defaultOpacity: opacity,
        extraParams: {if (isLayer) 'overlayOnly': 'true'},
      ),
    );
  }
  return sources;
}
