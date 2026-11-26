import 'package:app/landmarks/drafts/marker_draft.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../map/drawing/shape_dialogs.dart';
import '../../map/map_crosshair.dart';
import '../../waypoints/new_marker/marker_type.dart';
import '../../waypoints/waypoint_dialog/waypoint_data.dart';
import '../../waypoints/waypoint_dialog/waypoint_dialog.dart';
import '../../waypoints/waypoint_media.dart';
import '../dialogs/landmark_properties_dialog.dart';
import '../explorer_create_sheet.dart';
import 'ldk_editor.dart';

Future<void> createLdkContents(BuildContext context, LdkEditor editor, List<int> address) async {
  final type = await showLdkCreateDialog(context);
  if (type == null || !context.mounted) return;
  if (type.id == ExplorerCreateIds.folder) {
    final input = await showFolderNameDialog(context);
    if (input == null) return;
    final group = ldkEntry(ldkRoot(editor.file), address) as LandmarkTreeFolder;
    final names = group.children.whereType<LandmarkTreeFolder>().map((folder) => folder.name).toSet();
    var name = input.isEmpty ? 'Папка' : input;
    for (var i = 2; names.contains(name); i++) {
      name = '${input.isEmpty ? 'Папка' : input} $i';
    }
    await editor.appendFolder(address, name);
    return;
  }

  final container = ProviderScope.containerOf(context, listen: false);
  Future<void> save(MarkerDraft draft) => editor.appendObject(address, editor.services.creation.build(draft));
  switch (type.id) {
    case MarkerTypeIds.circle:
      return createCircleAtCrosshair(context, container, save: save);
    case MarkerTypeIds.text:
      return createTextAtCrosshair(context, container, save: save);
  }
  final at = container.read(mapCrosshairProvider);
  if (at == null) throw const FormatException('Карта ещё не готова');
  if (type.id == MarkerTypeIds.waypoint || type.id == MarkerTypeIds.photo || type.id == MarkerTypeIds.audio) {
    final WaypointData? data;
    if (type.id == MarkerTypeIds.waypoint) {
      data = await showWaypointDialog(context, pointLabel: 'Координаты центра экрана', fixedPoint: at);
    } else {
      final photo = type.id == MarkerTypeIds.photo;
      final bytes = await captureWaypointMedia(context, photo: photo);
      if (bytes == null) return;
      data = WaypointData(name: type.title, photo: photo ? bytes : null, audio: photo ? null : bytes);
    }
    if (data == null) return;
    final point = data.point ?? at;
    final names = editor.services.index.byType(LandmarkType.waypoint).map((item) => item.name);
    return save(
      MarkerDraft(
        type: LandmarkType.waypoint,
        latitude: point.latitude,
        longitude: point.longitude,
        name: data.name.trim().isEmpty ? nextWaypointName(names) : data.name.trim(),
        comment: data.comment,
        description: data.note,
        colorValue: data.colorValue,
        iconId: data.markerIconId,
        extraMetadata: {
          'type': data.type,
          LandmarkMetadata.userIconKey: ?data.iconId,
          LandmarkMetadata.websiteKey: ?data.website,
          LandmarkMetadata.keywordsKey: ?data.keywords,
          LandmarkMetadata.waypointPhotoKey: ?data.photo,
          LandmarkMetadata.waypointAudioKey: ?data.audio,
        },
      ),
    );
  }

  final props = await LandmarkPropertiesDialog.show(context, initial: LandmarkProperties(name: type.title));
  if (props == null) return;
  final metadata = LandmarkMetadata(
    entries: {
      LandmarkMetadata.nameKey: props.name.trim().isEmpty ? type.title : props.name.trim(),
      if (props.description.trim().isNotEmpty) LandmarkMetadata.descriptionKey: props.description,
      if (props.comment.trim().isNotEmpty) LandmarkMetadata.commentKey: props.comment,
      if (type.id == MarkerTypeIds.area) LandmarkMetadata.closedKey: false,
    },
  );
  final location = LandmarkLocation(latitude: at.latitude, longitude: at.longitude);
  final points = [WaypointObject(location: location)];
  final object = switch (type.id) {
    MarkerTypeIds.set => SetObject(userMetadata: metadata, waypoints: points),
    MarkerTypeIds.route => RouteObject(userMetadata: metadata, waypoints: points),
    MarkerTypeIds.path => TrackObject(
      userMetadata: metadata,
      segments: [
        TrackSegment(locations: [location]),
      ],
    ),
    MarkerTypeIds.area => AreaObject(
      userMetadata: metadata,
      polygons: [
        AreaPolygon(outline: [location]),
      ],
    ),
    _ => throw const FormatException('Неизвестный вид метки'),
  };
  await editor.appendObject(address, editor.services.compositeCreation.prepare(object));
}
