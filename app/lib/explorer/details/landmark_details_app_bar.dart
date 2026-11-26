import 'package:flutter/material.dart';

import '../../map/screens/available_maps/maps_app_bar.dart';

/// Шапка детализации — как у «Локальных меток»: ☰ | «Локальные метки» над
/// именем | ✕, ⋮.
class LandmarkDetailsAppBar extends StatelessWidget {
  const LandmarkDetailsAppBar({
    super.key,
    required this.displayName,
    required this.onMenu,
    required this.onClose,
    required this.onMore,
    this.explorerMenu,
  });

  final String displayName;

  /// ☰ — боковая панель проводника.
  final VoidCallback onMenu;
  final VoidCallback onClose;

  /// ⋮ — краткое меню элемента.
  final VoidCallback onMore;
  final List<PopupMenuEntry<String>> Function(BuildContext)? explorerMenu;

  @override
  Widget build(BuildContext context) {
    if (explorerMenu case final menu?) {
      final theme = Theme.of(context);
      return Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          bottom: false,
          child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: IconButton(
              key: const Key('maps_menu_button'),
              tooltip: 'Открыть',
              onPressed: onMenu,
              icon: const Icon(Icons.menu),
            ),
            title: Text('Локальные метки', style: theme.textTheme.titleMedium),
            subtitle: Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('maps_close_button'),
                  tooltip: 'Закрыть',
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
                PopupMenuButton<String>(key: const Key('maps_more_button'), tooltip: 'Ещё', itemBuilder: menu),
              ],
            ),
          ),
        ),
      );
    }
    return MapsAppBar(
      title: 'Локальные метки',
      subtitle: displayName,
      onMenu: onMenu,
      onClose: onClose,
      onMore: onMore,
    );
  }
}
