import 'package:flutter/material.dart';

import 'marker_type.dart';

/// One row of the «Новая метка» sheet: icon, title and the optional
/// explanation under it. Every row looks equally available.
class MarkerTypeItem extends StatelessWidget {
  const MarkerTypeItem({super.key, required this.type, required this.onTap, this.compact = false});

  static const Color iconColor = Color(0xFF333333);
  static const Color titleColor = Color(0xFF212121);
  static const Color subtitleColor = Color(0xFF757575);

  final MarkerType type;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final subtitle = type.subtitle;
    final nested = compact && type.parentId != null;
    const iconColumnWidth = 32.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: nested ? iconColumnWidth : 0, bottom: compact ? 0 : 12),
      child: InkWell(
        key: Key('marker_type_${type.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact && subtitle == null ? 48 : 56),
          child: Row(
            children: [
              SizedBox(width: iconColumnWidth, child: Icon(type.icon, size: nested ? 18 : 24, color: iconColor)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        fontStyle: nested ? FontStyle.italic : FontStyle.normal,
                        color: titleColor,
                      ),
                    ),
                    if (subtitle != null)
                      Text(subtitle, style: const TextStyle(fontSize: 13, color: subtitleColor, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
