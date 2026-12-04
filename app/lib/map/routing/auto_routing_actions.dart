import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../app/landmark_services_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../waypoints/waypoint_dialog/marker_group.dart';
import '../../waypoints/waypoint_dialog/waypoint_dialog.dart';
import '../drawing/drawing_actions.dart';
import '../map_crosshair.dart';
import '../map_focus.dart';
import '../map_target.dart';
import 'auto_routing_controller.dart';

Future<void> startAutoRouting(BuildContext context, ProviderContainer container, {VoidCallback? onStarted}) async {
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  if (!container.read(autoRoutingEnabledProvider)) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.routingDeferred)));
    return;
  }
  if (container.read(mapCrosshairProvider) == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.projectionMapNotReady)));
    return;
  }
  final data = await showAutoRoutingDialog(context);
  if (data == null || !context.mounted) return;
  final services = container.read(landmarkServicesProvider);
  if (!await allowDrawingReplacement(context, services) || !context.mounted) return;
  final origin = container.read(mapCrosshairProvider);
  if (origin == null) return;
  final profile = await RoutingDefaultsStore.load();
  if (!context.mounted || services.editMode.isSaving || services.editMode.state.target != null) return;
  final names = services.index.items.map((item) => item.name).toSet();
  var number = 1;
  while (names.contains('${t.mapToolAutoRouting} $number')) {
    number++;
  }
  final name = data.name.trim().isEmpty ? '${t.mapToolAutoRouting} $number' : data.name.trim();
  final metadata = setMetadata(data, names, type: LandmarkType.track).withEntries({LandmarkMetadata.nameKey: name});
  container.read(crosshairMenuOpenProvider.notifier).close();
  container
      .read(autoRoutingProvider)
      .start(
        origin: LandmarkLocation(latitude: origin.latitude, longitude: origin.longitude),
        metadata: metadata,
        folder:
            folderFor(container.read(markerGroupFoldersProvider), data.groupId) ??
            container.read(markerGroupFoldersProvider).unsorted,
        profile: profile,
      );
  onStarted?.call();
}

Future<void> showRoutingPositions(BuildContext context, ProviderContainer container) async {
  final points = container.read(autoRoutingProvider).anchors;
  final focus = container.read(mapFocusProvider.notifier);
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.routingPositions),
      content: SizedBox(
        width: 440,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (i, point) in points.indexed)
              ListTile(
                title: Text('${t.routingPosition} ${i + 1}'),
                subtitle: Text('${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}'),
                onTap: () {
                  Navigator.pop(context);
                  focus.focus(LatLng(point.latitude, point.longitude));
                },
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
    ),
  );
}
