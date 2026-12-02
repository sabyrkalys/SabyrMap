import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/landmark_services_provider.dart';
import '../../landmarks/drafts/marker_draft.dart';
import '../../landmarks/drafts/metadata_patch.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../landmarks/services/metadata_editor.dart';
import '../../landmarks/services/shape_defaults.dart';
import '../../landmarks/validation/validation_result.dart';
import '../../landmarks/validation/waypoint_validator.dart';
import '../../waypoints/waypoint_dialog/marker_group.dart';
import '../../waypoints/waypoint_dialog/waypoint_data.dart';
import '../../waypoints/waypoint_dialog/waypoint_dialog.dart';
import '../map_crosshair.dart';
import 'drawing_actions.dart';

class DrawingPreview extends Notifier<LandmarkObject?> {
  @override
  LandmarkObject? build() => null;
  void show(LandmarkObject? object) => state = object;
}

final drawingPreviewProvider = NotifierProvider<DrawingPreview, LandmarkObject?>(DrawingPreview.new);

double? parseRadius(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || !value.isFinite || value <= 0 || value > WaypointValidator.maxRadiusMeters ? null : value;
}

Future<void> createCircleAtCrosshair(
  BuildContext context,
  ProviderContainer container, {
  String? folder,
  Future<void> Function(MarkerDraft)? save,
}) => _createShapeAtCrosshair(context, container, LandmarkType.circle, folder: folder, save: save);

Future<void> createTextAtCrosshair(
  BuildContext context,
  ProviderContainer container, {
  String? folder,
  Future<void> Function(MarkerDraft)? save,
}) => _createShapeAtCrosshair(context, container, LandmarkType.text, folder: folder, save: save);

Future<void> _createShapeAtCrosshair(
  BuildContext context,
  ProviderContainer container,
  LandmarkType type, {
  String? folder,
  Future<void> Function(MarkerDraft)? save,
}) async {
  final at = container.read(mapCrosshairProvider);
  final messenger = ScaffoldMessenger.of(context);
  if (at == null) {
    messenger.showSnackBar(const SnackBar(content: Text('Карта ещё не готова')));
    return;
  }
  final services = container.read(landmarkServicesProvider);
  final preview = container.read(drawingPreviewProvider.notifier);
  final center = LandmarkLocation(latitude: at.latitude, longitude: at.longitude);
  Future<bool> submit(WaypointData data) async {
    final name = data.name.trim().isEmpty
        ? nextDrawingName(type, services.index.byType(type).map((i) => i.name))
        : data.name.trim();
    final point = data.point ?? at;
    final folders = container.read(markerGroupFoldersProvider);
    final draft = MarkerDraft(
      type: type,
      latitude: point.latitude,
      longitude: point.longitude,
      name: name,
      radiusMeters: data.radiusMeters,
      text: type == LandmarkType.text ? name : null,
      comment: data.comment,
      description: data.note,
      colorValue: data.colorValue,
      targetFolder: folder != null && data.groupId == WaypointData.unsortedGroupId
          ? folder
          : folderFor(folders, data.groupId),
      extraMetadata: {
        if (data.shapeStyle case final style?) LandmarkMetadata.styleKey: style.encode(),
        if (data.website?.isNotEmpty ?? false) LandmarkMetadata.websiteKey: data.website!,
        if (data.keywords?.isNotEmpty ?? false) LandmarkMetadata.keywordsKey: data.keywords!,
      },
    );
    try {
      if (save == null) {
        final path = await services.creation.create(draft);
        services.onScreen.show(path);
      } else {
        await save(draft);
      }
      await rememberShapeChoices(data, type: type);
      if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text('«$name» сохранено')));
      return true;
    } on ValidationException catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Не удалось сохранить: ${error.errors.join('; ')}')));
      }
      return false;
    } on Exception catch (error) {
      if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
      return false;
    }
  }

  try {
    await showShapePropertiesDialog(
      context,
      type,
      onRadius: type == LandmarkType.circle
          ? (radius) => preview.show(CircleObject(center: center, radiusMeters: radius))
          : null,
      onSubmit: submit,
    );
  } finally {
    preview.show(null);
  }
}

Future<void> rememberShapeChoices(WaypointData data, {required LandmarkType type}) async {
  final previous = await ShapeDefaultsStore.load();
  final chosen = data.shapeStyle;
  final style = chosen == null
      ? previous.style
      : type == LandmarkType.text
      ? previous.style.copyWith(placement: chosen.placement)
      : previous.style.copyWith(fill: chosen.fill);
  await ShapeDefaultsStore.save(
    ShapeDefaults(
      radiusMeters: data.radiusMeters ?? previous.radiusMeters,
      kilometres: data.radiusMeters == null ? previous.kilometres : data.radiusInKilometres,
      style: style,
    ),
  );
}

bool isShape(LandmarkObject object) => object is AreaObject || object is CircleObject || object is TextObject;

Future<bool> editShapeProperties(
  BuildContext context,
  LandmarkObject object, {
  required MetadataEditor editor,
  required Future<void> Function(LandmarkObject) save,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await showShapePropertiesDialog(
    context,
    object.type,
    existing: object,
    onSubmit: (data) async {
      try {
        await save(applyShapeProperties(object, data, editor));
        await rememberShapeChoices(data, type: object.type);
        return true;
      } on Exception catch (error) {
        if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
        return false;
      }
    },
  );
  return result != null;
}

/// A pure edit of geometry and metadata; unknown metadata and legacy text sizes survive.
LandmarkObject applyShapeProperties(LandmarkObject object, WaypointData data, MetadataEditor editor) {
  final name = data.name.trim().isEmpty ? object.userMetadata.name ?? 'Текст' : data.name.trim();
  final metadata = editor.apply(
    object.userMetadata,
    MetadataPatch(
      set: {
        LandmarkMetadata.nameKey: object is TextObject && name == object.text ? object.userMetadata.name : name,
        LandmarkMetadata.colorKey: data.colorValue,
        LandmarkMetadata.commentKey: data.comment?.trim().isNotEmpty == true ? data.comment!.trim() : null,
        LandmarkMetadata.descriptionKey: data.note.trim().isNotEmpty ? data.note.trim() : null,
        LandmarkMetadata.websiteKey: data.website?.trim().isNotEmpty == true ? data.website!.trim() : null,
        LandmarkMetadata.keywordsKey: data.keywords?.trim().isNotEmpty == true ? data.keywords!.trim() : null,
        if (data.shapeStyle case final style?)
          LandmarkMetadata.styleKey: style.encode(existing: object.userMetadata.style),
      },
    ),
  );
  final point = data.point == null
      ? null
      : LandmarkLocation(latitude: data.point!.latitude, longitude: data.point!.longitude);
  if (object is CircleObject || object is TextObject) {
    final at = point ?? (object is CircleObject ? object.center : (object as TextObject).location);
    final validation = WaypointValidator.validate(
      MarkerDraft(
        type: object.type,
        latitude: at.latitude,
        longitude: at.longitude,
        name: data.name.trim() == object.userMetadata.name || object is TextObject && data.name.trim() == object.text
            ? null
            : name,
        radiusMeters: data.radiusMeters ?? (object is CircleObject ? object.radiusMeters : null),
        text: object is TextObject ? name : null,
        colorValue: data.colorValue,
        comment: data.comment,
        description: data.note,
      ),
    );
    if (!validation.isValid) throw ValidationException(validation.errors);
  }
  return switch (object) {
    AreaObject() => object.withUserMetadata(metadata),
    CircleObject() => object.copyWith(center: point, radiusMeters: data.radiusMeters).withUserMetadata(metadata),
    TextObject() => object.copyWith(location: point, text: name).withUserMetadata(metadata),
    _ => throw ArgumentError('Not a shape'),
  };
}
