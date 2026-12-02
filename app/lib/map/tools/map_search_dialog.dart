import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;
import 'package:path/path.dart' as p;

import '../../app/landmark_services_provider.dart';
import '../../explorer/details/landmark_geometry.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/explorer/listing/landmark_item.dart';
import '../../landmarks/index/landmark_index.dart';
import '../../settings/settings_service.dart';
import '../../waypoints/waypoint_dialog/coords_system.dart';
import '../map_focus.dart';
import 'map_search_coordinates.dart';

Future<void> showMapSearch(BuildContext context, WidgetRef ref, {bool byName = false}) async {
  final services = ref.read(landmarkServicesProvider);
  final mapFocus = ref.read(mapFocusProvider.notifier);
  final system = ref.read(settingsServiceProvider).value.display.coordinateSystem;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  final selection = await showDialog<Object>(
    context: context,
    builder: (_) => MapSearchDialog(
      index: services.index,
      system: system == 'sk42' ? CoordsSystem.sk42 : CoordsSystem.wgs84,
      byName: byName,
    ),
  );
  if (!navigator.mounted) return;
  if (selection is LatLng) {
    mapFocus.focus(selection);
  } else if (selection is LandmarkItem) {
    final object = await services.geometry.objectFor(selection);
    if (!navigator.mounted) return;
    if (LandmarkGeometry.boundsOf(object) case (final south, final west, final north, final east)) {
      final southwest = LatLng(south, west);
      final northeast = LatLng(north, east);
      if (southwest == northeast) {
        mapFocus.focus(southwest);
      } else {
        mapFocus.fit(LatLngBounds(southwest: southwest, northeast: northeast));
      }
    } else if (messenger case final state? when state.mounted) {
      state.showSnackBar(SnackBar(content: Text(labels.mapSearchNoLocation)));
    }
  }
}

enum _SearchMode { wgs84, sk42, landmarks }

class MapSearchDialog extends StatefulWidget {
  const MapSearchDialog({super.key, required this.index, required this.system, this.byName = false});

  final LandmarkIndex index;
  final CoordsSystem system;
  final bool byName;

  @override
  State<MapSearchDialog> createState() => _MapSearchDialogState();
}

class _MapSearchDialogState extends State<MapSearchDialog> {
  late var _mode = widget.byName
      ? _SearchMode.landmarks
      : widget.system == CoordsSystem.sk42
      ? _SearchMode.sk42
      : _SearchMode.wgs84;
  final _wgs84 = TextEditingController();
  final _sk42 = TextEditingController();
  final _name = TextEditingController();
  bool _coordinateError = false;

  TextEditingController get _coordinates => _mode == _SearchMode.sk42 ? _sk42 : _wgs84;

  bool get _byName => _mode == _SearchMode.landmarks;

  @override
  void dispose() {
    _wgs84.dispose();
    _sk42.dispose();
    _name.dispose();
    super.dispose();
  }

  void _locate() {
    final point = parseMapSearchCoordinates(
      _coordinates.text,
      _mode == _SearchMode.sk42 ? CoordsSystem.sk42 : CoordsSystem.wgs84,
    );
    if (point == null) {
      setState(() => _coordinateError = true);
    } else {
      Navigator.of(context).pop(point);
    }
  }

  Widget _searchResults(AppLocalizations labels) => ListenableBuilder(
    listenable: widget.index,
    builder: (context, _) {
      final query = _name.text.trim().toLowerCase();
      if (query.isEmpty) return const SizedBox.shrink();
      if (!widget.index.isReady) return const LinearProgressIndicator();
      final matches = widget.index.items
          .where((item) => item.name.toLowerCase().contains(query))
          .take(21)
          .toList(growable: false);
      if (matches.isEmpty) return Text(labels.mapSearchNoResults);
      final names = <String, int>{};
      for (final item in matches.take(20)) {
        names.update(item.name, (count) => count + 1, ifAbsent: () => 1);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in matches.take(20))
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.place_outlined),
              title: Text(item.name),
              subtitle: names[item.name]! > 1
                  ? Text(
                      p.relative(item.filePath, from: widget.index.root),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(item),
            ),
          if (matches.length > 20) Text(labels.mapSearchRefine),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final options = {
      _SearchMode.wgs84: labels.mapSearchWgs84,
      _SearchMode.sk42: labels.mapSearchSk42,
      _SearchMode.landmarks: labels.mapSearchLandmarks,
    };
    return AlertDialog(
      key: const Key('map_search_dialog'),
      scrollable: true,
      title: Text(labels.mapToolSearch),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in options.entries)
                  ChoiceChip(
                    key: Key('map_search_mode_${option.key.name}'),
                    label: Text(option.value),
                    selected: _mode == option.key,
                    onSelected: (_) => setState(() {
                      _mode = option.key;
                      _coordinateError = false;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_byName) ...[
              TextField(
                key: const Key('map_search_name'),
                controller: _name,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: labels.mapSearchName),
              ),
              const SizedBox(height: 8),
              _searchResults(labels),
            ] else
              TextField(
                key: const Key('map_search_coordinates'),
                controller: _coordinates,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _locate(),
                onChanged: (_) {
                  if (_coordinateError) setState(() => _coordinateError = false);
                },
                decoration: InputDecoration(
                  labelText: labels.mapSearchCoordinates,
                  hintText: _mode == _SearchMode.sk42 ? 'X = 5700000  Y = 3160000' : '51.5007, -0.1246',
                  errorText: _coordinateError ? labels.mapSearchInvalid : null,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(labels.cancel)),
        if (!_byName) TextButton(key: const Key('map_search_go'), onPressed: _locate, child: Text(labels.mapSearchGo)),
      ],
    );
  }
}
