import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../explorer/details/landmark_details_format.dart';
import '../explorer/item_row.dart';
import '../l10n/app_localizations.dart';
import '../landmarks/composite/statistics/elevation_profile.dart';
import '../landmarks/explorer/listing/landmark_item.dart';
import '../landmarks/models/landmark_file.dart';
import '../settings/settings_model.dart';
import '../widgets/quick_entrance.dart';

enum MapLandmarkAction { sheet, details, openPhoto, playAudio }

typedef MapLandmarkChoice = ({LandmarkItem item, MapLandmarkAction action});

/// MapLibre can return the same landmark from its symbol, label and hit layer.
List<String> tappedLandmarkPaths(Iterable<dynamic> features) => {
  for (final feature in features)
    if (feature is Map && feature['properties'] is Map)
      if ((feature['properties'] as Map)['path'] case final String path) path,
}.toList();

Future<MapLandmarkChoice?> showMapLandmarkPicker(
  BuildContext context, {
  required Offset anchor,
  required Offset crosshair,
  required List<LandmarkItem> items,
  required LandmarkItem? Function(String path) findParent,
  required UnitSettings units,
  Map<String, Uint8List> photos = const {},
  Set<String> recordings = const {},
  Map<String, List<WaypointObject>> setWaypoints = const {},
}) {
  final groups = <String, (LandmarkItem?, List<LandmarkItem>)>{};
  for (final item in items) {
    final parent = item.isNested ? findParent(item.filePath) : null;
    groups.putIfAbsent(item.filePath, () => (parent, [])).$2.add(item);
  }
  final media = MediaQuery.of(context);
  final style = Theme.of(context).textTheme.bodyLarge!;
  final textWidth = TextPainter(textDirection: Directionality.of(context), textScaler: media.textScaler);
  var contentWidth = 0.0;
  for (final (parent, children) in groups.values) {
    for (final item in [?parent, ...children]) {
      textWidth.text = TextSpan(text: item.name, style: style);
      textWidth.layout();
      contentWidth = math.max(contentWidth, textWidth.width + (parent == item && children.length > 1 ? 108 : 66));
    }
  }
  textWidth.dispose();
  final maxWidth = math.min(media.size.shortestSide * .53, media.size.width - media.padding.horizontal - 16);
  final hasNestedItems = items.any((item) => item.isNested);
  final minWidth = math.min(maxWidth, hasNestedItems ? 232.0 : (photos.isEmpty ? 156.0 : 224.0));
  final width = contentWidth.clamp(minWidth, maxWidth).toDouble();
  return showGeneralDialog<MapLandmarkChoice>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.transparent,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: media.disableAnimations ? Duration.zero : QuickEntrance.duration,
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
      child: child,
    ),
    pageBuilder: (context, _, _) => CustomSingleChildLayout(
      delegate: _PickerLayout(anchor: anchor, crosshair: crosshair, insets: media.padding, width: width),
      child: _LandmarkPicker(
        groups: groups.values.toList(),
        count: items.length,
        units: units,
        photos: photos,
        recordings: recordings,
        setWaypoints: setWaypoints,
      ),
    ),
  );
}

class _PickerLayout extends SingleChildLayoutDelegate {
  const _PickerLayout({required this.anchor, required this.crosshair, required this.insets, required this.width});

  final Offset anchor;
  final Offset crosshair;
  final EdgeInsets insets;
  final double width;
  static const _gap = 22.0;
  static const _margin = 8.0;

  ({Rect above, Rect below}) _availableBands(Size size) {
    final left = insets.left + _margin;
    final right = math.max(left, size.width - insets.right - _margin);
    final top = insets.top + _margin;
    final bottom = math.max(top, size.height - insets.bottom - _margin);
    final cardWidth = math.min(width, right - left);
    final x = (anchor.dx - cardWidth / 2).clamp(left, right - cardWidth).toDouble();
    final aboveEnd = (anchor.dy - _gap).clamp(top, bottom).toDouble();
    final belowStart = (anchor.dy + _gap).clamp(top, bottom).toDouble();
    final crosshairBounds = Rect.fromCenter(center: crosshair, width: 24, height: 24);
    var above = Rect.fromLTRB(x, top, x + cardWidth, aboveEnd);
    var below = Rect.fromLTRB(x, belowStart, x + cardWidth, bottom);
    // Keep the scrollable list in one band. Clamping just its position
    // would let a tall list cover the selected point or the crosshair.
    if (above.overlaps(crosshairBounds)) {
      above = Rect.fromLTRB(x, math.min(aboveEnd, crosshairBounds.bottom), x + cardWidth, aboveEnd);
    }
    if (below.overlaps(crosshairBounds)) {
      below = Rect.fromLTRB(x, belowStart, x + cardWidth, math.max(belowStart, crosshairBounds.top));
    }
    return (above: above, below: below);
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final bands = _availableBands(size);
    final height = math.max(bands.above.height, bands.below.height);
    return BoxConstraints.tightFor(width: bands.above.width).copyWith(maxHeight: math.min(size.height * .7, height));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final bands = _availableBands(size);
    if (bands.above.height >= childSize.height) {
      return Offset(bands.above.left, bands.above.bottom - childSize.height);
    }
    return bands.below.topLeft;
  }

  @override
  bool shouldRelayout(_PickerLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      crosshair != oldDelegate.crosshair ||
      insets != oldDelegate.insets ||
      width != oldDelegate.width;
}

class _LandmarkPicker extends StatefulWidget {
  const _LandmarkPicker({
    required this.groups,
    required this.count,
    required this.units,
    required this.photos,
    required this.recordings,
    this.setWaypoints = const {},
  });

  final List<(LandmarkItem?, List<LandmarkItem>)> groups;
  final int count;
  final UnitSettings units;
  final Map<String, Uint8List> photos;
  final Set<String> recordings;
  final Map<String, List<WaypointObject>> setWaypoints;

  @override
  State<_LandmarkPicker> createState() => _LandmarkPickerState();
}

class _LandmarkPickerState extends State<_LandmarkPicker> {
  late final Set<String> _expanded = {if (widget.groups.length == 1) ?widget.groups.single.$1?.path};

  void _pick(LandmarkItem item, [MapLandmarkAction action = MapLandmarkAction.sheet]) =>
      Navigator.of(context).pop((item: item, action: action));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final expandablePaths = <String>[
      ...widget.groups.map((entry) => entry.$1?.path).whereType<String>(),
      ...widget.setWaypoints.keys,
    ];
    final hasMultiple = widget.groups.length > 1 || widget.setWaypoints.isNotEmpty;
    final cards = <Widget>[
      for (final (parent, children) in widget.groups)
        if (parent == null)
          for (final item in children)
            if (widget.setWaypoints[item.path] case final setChildren? when setChildren.isNotEmpty)
              _card(Column(mainAxisSize: MainAxisSize.min, children: _setGroupRows(item, setChildren, colors)))
            else
              _card(_row(item))
        else if (widget.count == 1 &&
            (widget.photos.containsKey(children.single.path) || widget.recordings.contains(children.single.path)))
          _card(_row(children.single, parent: parent))
        else
          _card(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: ValueKey('map_landmark_group_${parent.path}'),
                  dense: true,
                  leading: Icon(
                    ItemRow.iconFor(parent.type),
                    color: parent.colorValue == null ? colors.primary : Color(parent.colorValue!),
                  ),
                  title: Text(parent.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: widget.groups.length == 1
                      ? null
                      : _expanded.contains(parent.path)
                      ? const Icon(Icons.expand_less)
                      : Text('${children.length}  ⌄'),
                  onTap: widget.groups.length == 1
                      ? () => _pick(parent)
                      : () => setState(() {
                          if (!_expanded.remove(parent.path)) _expanded.add(parent.path);
                        }),
                ),
                if (_expanded.contains(parent.path))
                  for (final item in children) _row(item, parent: parent),
              ],
            ),
          ),
      if (hasMultiple && expandablePaths.isNotEmpty)
        _card(
          InkWell(
            key: const Key('map_landmark_picker_expand_all'),
            onTap: () {
              if (_expanded.isNotEmpty) {
                Navigator.of(context).pop();
              } else {
                setState(() => _expanded.addAll(expandablePaths));
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _expanded.isNotEmpty
                    ? [
                        Icon(Icons.close, size: 16, color: colors.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Text(
                          'Закрыть',
                          style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: colors.onSurfaceVariant),
                        ),
                      ]
                    : [
                        Icon(Icons.expand_more, size: 18, color: colors.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Text(
                          '${widget.count} элем.',
                          style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.expand_more, size: 18, color: colors.onSurfaceVariant),
                      ],
              ),
            ),
          ),
        ),
    ];
    return Material(
      key: const Key('map_landmark_picker'),
      type: MaterialType.transparency,
      child: ListView.separated(
        padding: EdgeInsets.zero,
        primary: false,
        shrinkWrap: true,
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(height: 4),
        itemBuilder: (_, index) => cards[index],
      ),
    );
  }

  Widget _card(Widget child) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: 4,
    borderRadius: BorderRadius.circular(6),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  List<Widget> _setGroupRows(LandmarkItem setItem, List<WaypointObject> children, ColorScheme colors) {
    final isExpanded = _expanded.contains(setItem.path);
    final setColor = setItem.colorValue == null ? colors.primary : Color(setItem.colorValue!);
    return [
      Row(
        children: [
          Expanded(
            child: InkWell(
              key: ValueKey('map_landmark_pick_${setItem.path}'),
              onTap: () => _pick(setItem),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Icon(ItemRow.iconFor(setItem.type), size: 22, color: setColor),
                    const SizedBox(width: 14),
                    Expanded(child: Text(setItem.name, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ),
            ),
          ),
          ColoredBox(color: Theme.of(context).dividerColor, child: const SizedBox(width: 1, height: 28)),
          InkWell(
            key: ValueKey('map_landmark_group_toggle_${setItem.path}'),
            onTap: () => setState(() {
              if (!_expanded.remove(setItem.path)) _expanded.add(setItem.path);
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(isExpanded ? Icons.expand_less : Icons.expand_more, size: 18, color: colors.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text('${children.length}', style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ],
      ),
      if (isExpanded)
        for (final (i, wp) in children.indexed) ...[
          () {
            final alt = ElevationProfileBuilder.elevationOf(wp.location);
            return ListTile(
              key: ValueKey('map_landmark_set_wp_${setItem.path}_$i'),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.only(left: 26, right: 12),
              leading: Icon(ItemRow.iconFor(LandmarkType.waypoint), size: 18, color: setColor),
              title: Text(
                wp.userMetadata.name?.trim().isNotEmpty == true ? wp.userMetadata.name!.trim() : 'Точка ${i + 1}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: alt == null
                  ? null
                  : Text(
                      DetailsFormat.elevation(alt, units: widget.units),
                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF757575)),
                    ),
              onTap: () => _pick(setItem),
            );
          }(),
        ],
    ];
  }

  Widget _subtitleLines(LandmarkItem item) {
    final description = item.description?.trim();
    final altitude = item.maxElevationMeters;
    final lines = <String>[
      if (altitude != null) DetailsFormat.elevation(altitude, units: widget.units),
      if (description != null && description.isNotEmpty) description,
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final line in lines)
          Text(
            line,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF757575)),
          ),
      ],
    );
  }

  Widget _row(LandmarkItem item, {LandmarkItem? parent}) {
    if (widget.photos[item.path] case final photo?) return _photoRow(item, photo, parent);
    final hasRecording = widget.recordings.contains(item.path);
    final hasSubtitle = item.maxElevationMeters != null || (item.description?.trim().isNotEmpty ?? false);
    final isTrack = item.type == LandmarkType.track || item.type == LandmarkType.route;
    final color = item.colorValue == null ? Theme.of(context).colorScheme.primary : Color(item.colorValue!);
    if (isTrack) {
      final gain = item.elevationGainMeters == null
          ? '•'
          : '+${DetailsFormat.elevation(item.elevationGainMeters!, units: widget.units)}';
      final duration = item.durationMs == null ? '•' : DetailsFormat.duration(item.durationMs!);
      return InkWell(
        key: ValueKey('map_landmark_pick_${item.path}'),
        onTap: () => _pick(item),
        onLongPress: () => _pick(item, MapLandmarkAction.details),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(ItemRow.iconFor(item.type), size: 22, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('ПОДЪЁМ', style: TextStyle(fontSize: 9, color: Color(0xFF757575))),
                              Text(gain, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('ВРЕМЯ', style: TextStyle(fontSize: 9, color: Color(0xFF757575))),
                              Text(duration, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    final tile = ListTile(
      key: ValueKey('map_landmark_pick_${item.path}'),
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.only(left: parent == null ? 14 : 26, right: 12),
      leading: Icon(
        hasRecording ? Icons.mic_none_outlined : ItemRow.iconFor(item.type),
        size: 20,
        color: color,
      ),
      title: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: hasSubtitle ? _subtitleLines(item) : null,
      onTap: () => _pick(item),
      onLongPress: () => _pick(item, hasRecording ? MapLandmarkAction.playAudio : MapLandmarkAction.details),
    );
    if (parent == null || !hasRecording) return tile;
    return Row(
      children: [
        Expanded(child: tile),
        _parentButton(item, parent),
      ],
    );
  }

  Widget _photoRow(LandmarkItem item, Uint8List photo, LandmarkItem? parent) {
    final theme = Theme.of(context);
    final hasSubtitle = item.maxElevationMeters != null || (item.description?.trim().isNotEmpty ?? false);
    return Row(
      children: [
        Expanded(
          child: InkWell(
            key: ValueKey('map_landmark_pick_${item.path}'),
            onTap: () => _pick(item),
            onLongPress: () => _pick(item, MapLandmarkAction.openPhoto),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.camera_alt_outlined, size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (hasSubtitle) _subtitleLines(item),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 104,
                    child: Image.memory(
                      photo,
                      fit: BoxFit.contain,
                      cacheWidth: 320,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (parent != null) ...[
          ColoredBox(color: theme.dividerColor, child: const SizedBox(width: 1, height: 80)),
          _parentButton(item, parent),
        ],
      ],
    );
  }

  Widget _parentButton(LandmarkItem item, LandmarkItem parent) => IconButton(
    key: ValueKey('map_landmark_parent_${item.path}'),
    tooltip: (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).waypointPhotoParent,
    onPressed: () => _pick(parent),
    icon: Icon(ItemRow.iconFor(parent.type), size: 20),
  );
}
