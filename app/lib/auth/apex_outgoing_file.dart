import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../share/landmark_documents.dart';
import 'apex_transfer_error.dart';

/// A fixed snapshot: retries send the same exported bytes.
class ApexOutgoingFile {
  ApexOutgoingFile({required this.name, required Uint8List bytes})
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    validateName(name);
    if (bytes.isEmpty) throw const ApexTransferException(ApexTransferErrorCode.fileUnavailable);
    if (bytes.length > maxBytes) throw const ApexTransferException(ApexTransferErrorCode.fileTooLarge);
  }

  static const maxBytes = 1024 * 1024;
  static const extensions = {'.kml', '.kmz', '.gpx', '.ldk'};
  final String name;
  final Uint8List bytes;

  static bool supports(String path) => extensions.contains(p.extension(path).toLowerCase());

  static void validateName(String name) {
    if (name.isEmpty ||
        name.length > 120 ||
        !RegExp(r'^[\p{L}\p{N}._ -]+$', unicode: true).hasMatch(name) ||
        !supports(name)) {
      throw const ApexTransferException(ApexTransferErrorCode.invalidFileName);
    }
  }

  static Future<ApexOutgoingFile> read(String path, {String? contentUri}) async {
    final name = p.basename(path);
    validateName(name);
    try {
      return ApexOutgoingFile(
        name: name,
        bytes: await LandmarkDocuments.readExport(path, contentUri: contentUri, maxBytes: maxBytes),
      );
    } on ApexTransferException {
      rethrow;
    } on ExportFileTooLargeException {
      throw const ApexTransferException(ApexTransferErrorCode.fileTooLarge);
    } on Exception {
      throw const ApexTransferException(ApexTransferErrorCode.fileUnavailable);
    }
  }
}
