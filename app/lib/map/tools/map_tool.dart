import '../../l10n/app_localizations.dart';

/// Entries in the map tools picker, in the order shown by the reference UI.
enum MapTool {
  mapSearch,
  nameSearch,
  projectLocation,
  autoRouting,
  fastRouting,
  measure,
  slope,
  proximityAlert,
  info,
  openWith,
  share,
  copy;

  bool get nested => this == nameSearch || this == projectLocation || this == fastRouting;
  bool get coordinateAction => index >= info.index;

  String title(AppLocalizations t) => switch (this) {
    mapSearch => t.mapToolSearch,
    nameSearch => t.mapToolNameSearch,
    projectLocation => t.mapToolProjectLocation,
    autoRouting => t.mapToolAutoRouting,
    fastRouting => t.mapToolFastRouting,
    measure => t.mapToolMeasure,
    slope => t.mapToolSlope,
    proximityAlert => t.mapToolProximityAlert,
    info => t.mapToolInfo,
    openWith => t.mapToolOpenWith,
    share => t.mapToolShare,
    copy => t.mapToolCopy,
  };

  String? subtitle(AppLocalizations t) => switch (this) {
    mapSearch => t.mapToolSearchDescription,
    autoRouting => t.mapToolAutoRoutingDescription,
    measure => t.mapToolMeasureDescription,
    slope => t.mapToolSlopeDescription,
    proximityAlert => t.mapToolProximityAlertDescription,
    _ => null,
  };
}
