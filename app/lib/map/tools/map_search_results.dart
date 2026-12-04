import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;

import '../../l10n/app_localizations.dart';
import '../../settings/settings_model.dart';
import '../geo_utils.dart';
import 'map_tool_dialog.dart';

typedef ResolveSearchBounds = Future<LatLngBounds?> Function(String path);
typedef SearchHighlight = ({String name, LatLng point});

String normalizedMapName(String text) => text.toLowerCase().replaceAll('ё', 'е').trim().replaceAll(RegExp(r'\s+'), ' ');

class MapSearchNameHit {
  const MapSearchNameHit({
    required this.name,
    required this.point,
    required this.source,
    this.bounds,
    this.exact = false,
  });

  final String name;
  final LatLng point;
  final String source;
  final LatLngBounds? bounds;
  final bool exact;

  double distanceFrom(LatLng origin) =>
      distanceMeters(origin.latitude, origin.longitude, point.latitude, point.longitude);
  SearchHighlight get highlight => (name: name, point: point);
}

class MapSearchNameBatch {
  MapSearchNameBatch({
    required this.query,
    required this.origin,
    required Iterable<MapSearchNameHit> hits,
    this.mapUnavailable = false,
  }) : hits = hits.toList() {
    this.hits.sort((a, b) {
      final match = _rank(a).compareTo(_rank(b));
      if (match != 0) return match;
      final center = origin;
      if (center != null) {
        final distance = a.distanceFrom(center).compareTo(b.distanceFrom(center));
        if (distance != 0) return distance;
      }
      return a.name.compareTo(b.name);
    });
  }

  final String query;
  final LatLng? origin;
  final List<MapSearchNameHit> hits;
  final bool mapUnavailable;

  int _rank(MapSearchNameHit hit) {
    final name = normalizedMapName(hit.name);
    final input = normalizedMapName(query);
    if (hit.exact || name == input) return 0;
    return name.startsWith(input) ? 1 : 2;
  }

  List<MapSearchNameHit> get primary => hits.where((hit) => _rank(hit) < 2).toList(growable: false);
  List<MapSearchNameHit> get other => hits.where((hit) => _rank(hit) == 2).toList(growable: false);
}

class ShowMapSearchHits {
  const ShowMapSearchHits(this.hits);

  final List<MapSearchNameHit> hits;
}

class MapSearchHighlights extends Notifier<List<SearchHighlight>> {
  @override
  List<SearchHighlight> build() => const [];

  void show(Iterable<MapSearchNameHit> hits) => state = hits.map((hit) => hit.highlight).toList(growable: false);
}

final mapSearchHighlightsProvider = NotifierProvider<MapSearchHighlights, List<SearchHighlight>>(
  MapSearchHighlights.new,
);

Future<Object?> showMapNameResults(BuildContext context, MapSearchNameBatch batch, UnitSettings units) {
  final primary = batch.primary;
  final other = batch.other;
  return showMapToolDialog<Object>(
    context,
    builder: (context) {
      final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
      final theme = Theme.of(context);
      final origin = batch.origin;
      final rows = [
        if (primary.isNotEmpty) t.mapSearchPrimaryResults,
        ...primary,
        if (other.isNotEmpty) t.mapSearchOtherResults,
        ...other,
      ];
      return MapToolDialog(
        key: const Key('map_search_results'),
        isResultList: true,
        title: Text(
          batch.query.isEmpty ? t.mapSearchOnScreen : batch.query,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (batch.mapUnavailable)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Text(t.mapSearchMapUnavailable, style: theme.textTheme.bodySmall),
              ),
            if (rows.isEmpty)
              Padding(padding: const EdgeInsets.all(20), child: Text(t.mapSearchNoResults))
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  primary: false,
                  padding: EdgeInsets.zero,
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    if (row is String) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                        child: Text(row, style: theme.textTheme.labelLarge),
                      );
                    }
                    final hit = row as MapSearchNameHit;
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(hit.name),
                      subtitle: Text(
                        [
                          if (origin != null)
                            formatDistance(hit.distanceFrom(origin), units, languageCode: t.localeName),
                          hit.source,
                        ].join(' · '),
                      ),
                      onTap: () => Navigator.pop(context, hit),
                    );
                  },
                ),
              ),
          ],
        ),
        actions: [
          if (batch.hits.isNotEmpty)
            MapToolDialog.action(
              t.mapSearchShowAll,
              () => Navigator.pop(context, ShowMapSearchHits(batch.hits)),
              key: const Key('map_search_show_all'),
            ),
          MapToolDialog.action(t.cancel, () => Navigator.pop(context)),
        ],
      );
    },
  );
}
