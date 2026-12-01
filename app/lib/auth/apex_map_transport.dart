import 'dart:convert';

import 'package:http/http.dart' as http;

/// Sends an already encrypted, stable message to Apex. Key management and the
/// durable outbox must be established before this is connected to user data.
class ApexMapTransport {
  ApexMapTransport({required Uri apexBase, required http.Client client})
    : _client = client,
      _endpoint = _endpointFor(apexBase);

  final http.Client _client;
  final Uri _endpoint;

  static Uri _endpointFor(Uri base) {
    if (base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        (base.path.isNotEmpty && base.path != '/')) {
      throw const FormatException('Некорректный HTTPS-адрес Apex');
    }
    return base.replace(path: '/sso/map/sync');
  }

  /// Returns the queue ID; this does not mean a recipient has read the data.
  Future<String> send({
    required String token,
    required String encryptedText,
    String? departmentId,
    String? projectId,
  }) async {
    if (token.isEmpty || encryptedText.isEmpty || encryptedText.length > 262144) {
      throw const FormatException('Некорректное сообщение для Apex');
    }
    if (departmentId == null && projectId == null) throw const FormatException('Не выбрана область доставки');
    if (departmentId != null && !RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(departmentId)) {
      throw const FormatException('Некорректный отдел');
    }
    if (projectId != null && (projectId.length > 200 || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(projectId))) {
      throw const FormatException('Некорректный проект');
    }
    final request = http.Request('POST', _endpoint)
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({
        'userToken': token,
        'messageType': 'map',
        'encryptedText': encryptedText,
        'departmentId': ?departmentId,
        'projectId': ?projectId,
      });
    final response = await _client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw const FormatException('Сервер Apex не принял сообщение');
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const FormatException('Некорректный ответ сервера Apex');
    }
    if (decoded is! Map<String, dynamic> || decoded['success'] != true || decoded['data'] is! Map) {
      throw const FormatException('Сервер Apex не подтвердил постановку в очередь');
    }
    final data = decoded['data'] as Map;
    if (data['queued'] != true || data['id'] is! String || (data['id'] as String).isEmpty) {
      throw const FormatException('Сервер Apex не подтвердил постановку в очередь');
    }
    return data['id'] as String;
  }
}
