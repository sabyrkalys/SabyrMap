import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/app_text_scaler.dart';
import '../../services/layer_manager.dart';
import '../../state/map_layers_controller.dart';
import '../../tools/map_tool_dialog.dart';

/// Диалог имени набора: «Сохранить в избранное» и «Переименовать».
class FavoriteSetNameDialog extends StatefulWidget {
  const FavoriteSetNameDialog({super.key, required this.title, this.initialName = '', this.optionalName = false});

  final String title;
  final String initialName;
  final bool optionalName;

  /// Введённое имя без пробелов по краям; null — отмена.
  static Future<String?> ask(
    BuildContext context, {
    required String title,
    String initialName = '',
    bool optionalName = false,
  }) => showMapToolDialog<String>(
    context,
    builder: (_) => FavoriteSetNameDialog(title: title, initialName: initialName, optionalName: optionalName),
  );

  @override
  State<FavoriteSetNameDialog> createState() => _FavoriteSetNameDialogState();
}

class _FavoriteSetNameDialogState extends State<FavoriteSetNameDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty || widget.optionalName) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => MapToolDialog(
    title: Text(widget.title),
    widthFactor: MediaQuery.orientationOf(context) == Orientation.landscape ? .83 : .75,
    maxHeightFactor: .9,
    titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
    actionsPadding: const EdgeInsets.fromLTRB(12, 24, 12, 4),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Имя', style: MapToolDialog.bodyText.copyWith(color: MapToolDialog.accent, letterSpacing: .2)),
        TextField(
          key: const Key('favorite_set_name'),
          controller: _name,
          autofocus: true,
          cursorColor: MapToolDialog.accent,
          style: MapToolDialog.bodyText.copyWith(fontSize: 18 / AppTextScaler.factor, height: 1.25, letterSpacing: .2),
          decoration: InputDecoration(
            hintText: widget.optionalName ? 'Необязательно' : null,
            hintStyle: const TextStyle(color: Color(0xFF9E9E9E)),
            filled: false,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: MapToolDialog.accent)),
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: MapToolDialog.accent, width: 2)),
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      MapToolDialog.action('ОТМЕНА', () => Navigator.of(context).pop()),
      MapToolDialog.action('OK', _submit, key: const Key('favorite_set_ok')),
    ],
  );
}

/// «Сохранить в избранное»: текущая базовая карта, слои и их вид.
abstract final class FavoriteSetSaveDialog {
  static Future<void> show(BuildContext context, {VoidCallback? onSaved}) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final name = await FavoriteSetNameDialog.ask(context, title: 'Сохранить в избранные', optionalName: true);
    if (name == null) return;
    try {
      await container.read(mapLayersProvider.notifier).savePreset(name);
      onSaved?.call();
      messenger.showSnackBar(const SnackBar(content: Text('Набор сохранён')));
    } on LayerException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}
