import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../icons/icon_library_scanner.dart';
import '../settings/settings_service.dart';
import 'waypoint_edits.dart';
import 'waypoint_form_sheet.dart';

Future<void> editWaypoint(
  BuildContext context,
  WidgetRef ref,
  LandmarkItem item, {
  IconLibraryScanner? iconScanner,
}) async {
  final result = await showWaypointFormSheet(
    context,
    existing: item,
    iconScanner: iconScanner,
    markerColorArgb: ref.read(settingsServiceProvider).value.display.markerColorArgb,
  );
  if (result == null || !context.mounted) return;
  try {
    await ref
        .read(waypointEditsProvider)
        .update(
          item.path,
          name: result.name,
          type: result.type,
          note: result.note,
          color: result.color,
          iconFileName: result.iconFileName,
        );
  } on WaypointException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  }
}

Future<void> deleteWaypoint(BuildContext context, WidgetRef ref, LandmarkItem item) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Удалить метку?'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Отмена')),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Удалить')),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await ref.read(waypointEditsProvider).delete(item.path);
  } on WaypointException catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
  }
}
