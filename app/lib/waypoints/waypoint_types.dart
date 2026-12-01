const List<String> waypointTypes = ['generic', 'camp', 'water', 'danger', 'point'];

const String defaultWaypointType = 'generic';

const Map<String, String> waypointTypeColors = {
  'generic': '#607D8B',
  'camp': '#8D6E63',
  'water': '#2196F3',
  'danger': '#E53935',
  'point': '#43A047',
};

/// A dedicated category color. The generic category follows the map setting.
String? waypointCategoryColor(String? type) => type == defaultWaypointType ? null : waypointTypeColors[type];

const Map<String, String> waypointTypeLabels = {
  'generic': 'обычная',
  'camp': 'стоянка',
  'water': 'вода',
  'danger': 'опасность',
  'point': 'точка',
};
