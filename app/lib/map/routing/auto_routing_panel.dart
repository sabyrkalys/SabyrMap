import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../net/external_link.dart';
import '../../settings/settings_model.dart';
import '../drawing/set_panel.dart';
import '../geo_utils.dart';
import '../screens/layers_panel.dart' show onScreenPanelBackground;
import 'auto_routing_controller.dart';
import 'routing_engine.dart';

extension RoutingProfilePresentation on RoutingProfile {
  String title(AppLocalizations t) => switch (this) {
    RoutingProfile.car => t.routingCar,
    RoutingProfile.bicycle => t.routingBicycle,
    RoutingProfile.foot => t.routingFoot,
    RoutingProfile.manual => t.routingManual,
  };
  IconData get icon => switch (this) {
    RoutingProfile.car => Icons.directions_car_outlined,
    RoutingProfile.bicycle => Icons.directions_bike,
    RoutingProfile.foot => Icons.directions_walk,
    RoutingProfile.manual => Icons.edit_outlined,
  };
}

String routingFailureText(RoutingFailure failure, AppLocalizations t) => switch (failure) {
  RoutingFailure.noRoute => t.routingNoRoute,
  RoutingFailure.limit => t.routingLimit,
  RoutingFailure.invalidResponse => t.routingInvalidResponse,
  RoutingFailure.unavailable || RoutingFailure.cancelled => t.routingUnavailable,
};

Future<void> showRoutingSource(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    Future<void> open(String url) async {
      try {
        await openExternalLink(Uri.parse(url));
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.routingLinkFailed)));
        }
      }
    }

    return AlertDialog(
      scrollable: true,
      title: Text(t.routingSource),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.routingOnlineNotice),
          TextButton(
            onPressed: () => open('https://routing.openstreetmap.de/about.html'),
            child: const Text('FOSSGIS / OSRM'),
          ),
          TextButton(
            onPressed: () => open('https://www.openstreetmap.org/copyright'),
            child: const Text('© OpenStreetMap contributors'),
          ),
          TextButton(onPressed: () => open('https://www.openstreetmap.org/'), child: Text(t.routingFixMap)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
    );
  },
);

class AutoRoutingPanel extends StatelessWidget {
  const AutoRoutingPanel({
    super.key,
    required this.controller,
    required this.onPosition,
    required this.onFinish,
    required this.onCancel,
    required this.onSearch,
    this.units = const UnitSettings(),
    this.saving = false,
  });

  final AutoRoutingController controller;
  final VoidCallback onPosition, onFinish, onCancel, onSearch;
  final UnitSettings units;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final disabled = saving || controller.editMode.isSaving;
    final busy = controller.busy;
    final compact = TextButton.styleFrom(
      minimumSize: Size.zero,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
    );
    final seconds = controller.durationSeconds;
    return Container(
      key: const Key('auto_routing_panel'),
      padding: EdgeInsets.fromLTRB(12, 8, 8, 8 + SetPanel.bottomInset(context)),
      decoration: const BoxDecoration(
        color: onScreenPanelBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.directions_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  controller.editMode.state.target?.object.userMetadata.name ?? t.mapToolAutoRouting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: t.routingPositions,
                onPressed: disabled ? null : onSearch,
                icon: const Icon(Icons.search),
              ),
              IconButton(
                key: const Key('routing_finish'),
                tooltip: t.routingSave,
                onPressed: !disabled && controller.canSave ? onFinish : null,
                icon: const Icon(Icons.check),
              ),
              IconButton(
                key: const Key('routing_cancel'),
                tooltip: t.cancel,
                onPressed: disabled ? null : onCancel,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Row(
            children: [
              PopupMenuButton<RoutingProfile>(
                key: const Key('routing_profile'),
                enabled: !disabled && !busy,
                tooltip: controller.profile.title(t),
                icon: Icon(controller.profile.icon),
                initialValue: controller.profile,
                onSelected: controller.changeProfile,
                itemBuilder: (_) => [
                  for (final profile in RoutingProfile.values)
                    PopupMenuItem(
                      value: profile,
                      child: Row(children: [Icon(profile.icon), const SizedBox(width: 8), Text(profile.title(t))]),
                    ),
                ],
              ),
              Expanded(
                child: TextButton.icon(
                  key: const Key('routing_position'),
                  style: compact,
                  onPressed: disabled || busy ? null : onPosition,
                  icon: const Icon(Icons.add),
                  label: Text(t.routingPosition),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  key: const Key('routing_delete'),
                  style: compact,
                  onPressed: !disabled && controller.canDelete ? controller.removeLast : null,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(t.routingDelete),
                ),
              ),
            ],
          ),
          Text(
            '${t.routingPositions}: ${controller.anchors.length} · ${formatDistance(controller.distanceMeters, units, languageCode: t.localeName)}'
            '${seconds == null || controller.anchors.length < 2 ? '' : ' · ${t.routingMinutes((seconds / 60).ceil())}'}',
          ),
          if (busy) ...[const SizedBox(height: 4), const LinearProgressIndicator(), Text(t.routingCalculating)],
          if (controller.error case final error?)
            Row(
              children: [
                Expanded(
                  child: Text(
                    routingFailureText(error, t),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
                if (controller.canRetry)
                  TextButton(
                    key: const Key('routing_retry'),
                    style: compact,
                    onPressed: disabled || busy ? null : controller.retry,
                    child: Text(t.routingRetry),
                  ),
              ],
            ),
          if (controller.profile == RoutingProfile.manual)
            Text(t.routingManualHint, style: Theme.of(context).textTheme.bodySmall)
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('routing_source'),
                style: compact,
                onPressed: () => showRoutingSource(context),
                child: Text(t.routingOnlineSource),
              ),
            ),
        ],
      ),
    );
  }
}
