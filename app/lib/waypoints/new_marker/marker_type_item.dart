import 'package:flutter/material.dart';

import '../../theme/app_text_scaler.dart';
import 'marker_type.dart';

/// One row of the «Новая метка» sheet: icon, title and the optional
/// explanation under it. Every row looks equally available.
class MarkerTypeItem extends StatelessWidget {
  const MarkerTypeItem({
    super.key,
    required this.type,
    required this.onTap,
    this.compact = false,
    this.referenceSpacing = false,
  });

  static const Color iconColor = Color(0xFF333333);
  static const Color titleColor = Color(0xFF212121);
  static const Color subtitleColor = Color(0xFF757575);

  final MarkerType type;
  final VoidCallback onTap;
  final bool compact;

  /// Measured map-picker spacing; explorer dialogs keep their existing layout.
  final bool referenceSpacing;

  @override
  Widget build(BuildContext context) {
    final subtitle = type.subtitle;
    final nested = compact && type.parentId != null;
    final iconColumnWidth = referenceSpacing ? 24.0 : 32.0;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: nested && !referenceSpacing ? iconColumnWidth : 0,
        bottom: compact ? 0 : 12,
      ),
      child: InkWell(
        key: Key('marker_type_${type.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: referenceSpacing ? (subtitle == null ? 48 : 55.2) : (compact && subtitle == null ? 48 : 56),
          ),
          child: Padding(
            padding: referenceSpacing
                ? EdgeInsetsDirectional.fromSTEB(
                    nested ? 68 : 24,
                    subtitle == null ? 6 : 8,
                    6,
                    subtitle == null ? 6 : 8,
                  )
                : EdgeInsets.zero,
            child: Row(
              children: [
                SizedBox(
                  width: iconColumnWidth,
                  child: Icon(type.icon, size: nested ? 18 : 24, color: iconColor),
                ),
                SizedBox(width: referenceSpacing ? (nested ? 8 : 20) : 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        type.title,
                        style: TextStyle(
                          fontSize: referenceSpacing ? 18 / AppTextScaler.factor : 16,
                          height: referenceSpacing ? 1.22 : null,
                          letterSpacing: referenceSpacing ? 0 : null,
                          fontWeight: FontWeight.w400,
                          fontStyle: nested ? FontStyle.italic : FontStyle.normal,
                          color: titleColor,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: referenceSpacing ? 14 / AppTextScaler.factor : 13,
                            color: subtitleColor,
                            height: referenceSpacing ? 1.22 : 1.3,
                            letterSpacing: referenceSpacing ? 0 : null,
                            fontStyle: referenceSpacing ? FontStyle.italic : FontStyle.normal,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
