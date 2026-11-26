import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../icons/icon_library_scanner.dart';

class LandmarkListIcon extends StatelessWidget {
  const LandmarkListIcon({super.key, this.userIcon, required this.fallback, required this.color});

  final String? userIcon;
  final IconData fallback;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final id = userIcon;
    final standard = Icon(fallback, size: 24, color: color);
    if (id == null || p.isAbsolute(id) || p.split(id).any((part) => part == '..' || part == '.')) return standard;
    final format = iconFileFormatForPath(id);
    if (format == null) return standard;

    return FutureBuilder<File?>(
      future: _file(id),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return standard;
        return SizedBox.square(
          dimension: 24,
          child: format == IconFileFormat.svg
              ? SvgPicture.file(
                  file,
                  colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                  errorBuilder: (_, _, _) => standard,
                )
              : Image.file(file, fit: BoxFit.contain, errorBuilder: (_, _, _) => standard),
        );
      },
    );
  }

  static Future<File?> _file(String relative) async {
    try {
      final directory = await IconLibraryScanner().resolveBaseDirectory();
      final file = File(p.join(directory.path, relative));
      return await file.exists() ? file : null;
    } on Exception {
      return null;
    }
  }
}
