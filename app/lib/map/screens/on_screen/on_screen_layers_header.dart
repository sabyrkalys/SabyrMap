import 'package:flutter/material.dart';

import '../../../theme/app_text_scaler.dart';
import '../available_maps_screen.dart';
import 'favorite_set_save_dialog.dart';

/// The same compact header in either panel orientation.
class OnScreenLayersHeader extends StatelessWidget {
  const OnScreenLayersHeader({super.key});

  static const _gray = Color(0xFF616161);

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('layers_header'),
    color: const Color(0xFFCCCCCC),
    elevation: 2,
    child: SizedBox(
      height: 36,
      child: Row(
        children: [
          const SizedBox(width: 30, child: Icon(Icons.layers, size: 24, color: Color(0xFF212121))),
          const SizedBox(width: 4.8),
          const Expanded(
            child: Text(
              'Карты на экране',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18 / AppTextScaler.factor,
                height: 34 / 18,
                fontStyle: FontStyle.italic,
                color: Color(0xFF212121),
                letterSpacing: .6,
              ),
            ),
          ),
          _button(
            key: const Key('layers_header_maps'),
            label: 'Доступные карты',
            icon: const _FolderMapIcon(),
            onPressed: () {
              final nav = Navigator.of(context);
              nav.pop();
              nav.push(MaterialPageRoute<void>(builder: (_) => const AvailableMapsScreen()));
            },
          ),
          _button(
            key: const Key('layers_header_save'),
            label: 'Сохранить в избранные',
            icon: const Icon(Icons.bookmark_add, size: 24, color: _gray),
            onPressed: () => FavoriteSetSaveDialog.show(
              context,
              onSaved: () {
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ),
          const SizedBox(height: 20, child: VerticalDivider(width: 2, thickness: 1, color: Color(0xFFB0B0B0))),
          _button(
            key: const Key('layers_header_close'),
            label: 'Закрыть',
            icon: const Icon(Icons.close, size: 24, color: _gray),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
  );

  Widget _button({required Key key, required String label, required Widget icon, required VoidCallback onPressed}) =>
      SizedBox(
        width: 36,
        height: 36,
        child: IconButton(
          key: key,
          tooltip: label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          onPressed: onPressed,
          icon: icon,
        ),
      );
}

class _FolderMapIcon extends StatelessWidget {
  const _FolderMapIcon();
  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 24,
    height: 24,
    child: Stack(
      children: [
        Icon(Icons.folder, size: 24, color: Color(0xFF616161)),
        Positioned(left: 8, top: 9, child: Icon(Icons.map, size: 13, color: Color(0xFFCCCCCC))),
      ],
    ),
  );
}
