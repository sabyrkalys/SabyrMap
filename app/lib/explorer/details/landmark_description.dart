import 'dart:convert';

/// Shows description text from the source while the original markup stays
/// in metadata for export. Images are opened via the attachment controls.
String? landmarkDescription(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  if (!RegExp(r'</?[a-z][^>]*>', caseSensitive: false).hasMatch(value)) return value.trim();
  final plain = value
      .replaceAll(RegExp(r'<(script|style)\b[^>]*>.*?</\1\s*>', caseSensitive: false, dotAll: true), '')
      .replaceAll(RegExp(r'<br\s*/?>|</(?:p|div|li|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAllMapped(RegExp(r'&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos|nbsp);', caseSensitive: false), (match) {
        final entity = match[1]!.toLowerCase();
        final symbol = const {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '}[entity];
        if (symbol != null) return symbol;
        final hex = entity.startsWith('#x');
        final number = int.tryParse(entity.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
        return number == null || number > 0x10FFFF || (number >= 0xD800 && number <= 0xDFFF)
            ? match[0]!
            : String.fromCharCode(number);
      })
      .trim();
  return plain.isEmpty ? null : plain;
}

Map<String, String> landmarkSourceFields(Object? value) {
  if (value is! String) return const {};
  try {
    final data = jsonDecode(value);
    if (data is Map<String, dynamic>) {
      return {
        for (final entry in data.entries)
          if (entry.value is String) entry.key: entry.value as String,
      };
    }
  } on FormatException {
    return const {};
  }
  return const {};
}
