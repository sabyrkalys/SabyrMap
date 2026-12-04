import 'package:flutter/services.dart';

Future<void> openExternalLink(Uri uri) async {
  if (uri.scheme != 'https' || uri.host.isEmpty) throw ArgumentError('Expected an HTTPS link');
  await const MethodChannel('sabyrmap/external_links').invokeMethod<void>('open', uri.toString());
}
