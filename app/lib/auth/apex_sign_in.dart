import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'apex_map_transport.dart';
import 'apex_workspace.dart';
import 'apex_outgoing_file.dart';
import 'apex_transfer_error.dart';

class ApexSignIn {
  ApexSignIn({http.Client? client, String? clientId})
    : _client = client ?? http.Client(),
      _clientId = clientId ?? AppConfig.apexClientId;

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'apex_sso_token';
  static const _channel = MethodChannel('sabyrmap/apex_sso');
  final http.Client _client;
  final String _clientId;
  bool _cancelled = false;

  void close() {
    _cancelled = true;
    _client.close();
  }

  Future<String?> activeSubject() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    final result = await _post('validate', {'accessToken': token});
    if (result['active'] == true) {
      final subject = result['subject'];
      if (subject is! String || subject.trim().isEmpty) throw const FormatException('Нет идентификатора Apex');
      return subject;
    }
    await _storage.delete(key: _tokenKey);
    return null;
  }

  Future<bool> hasSession() async => await activeSubject() != null;

  Future<ApexWorkspace> loadWorkspace() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) throw const FormatException('Войдите в Apex');
    return const ApexWorkspaceClient().load(clientId: _clientId, token: token);
  }

  Future<String> sendPilotWaypoint({
    required ApexMapTransport transport,
    required String subject,
    required String projectId,
    required String ciphertext,
  }) async {
    if (!kDebugMode || !ciphertext.startsWith('sabyrmap-pilot-v1.')) {
      throw const FormatException('Тестовый обмен недоступен');
    }
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) throw const FormatException('Войдите в Apex');
    final session = await _post('validate', {'accessToken': token});
    if (session['active'] != true || session['subject'] != subject) {
      throw const FormatException('Учётная запись Apex изменилась');
    }
    return transport.send(token: token, encryptedText: ciphertext, projectId: projectId);
  }

  Future<String> sendAsset({
    required ApexMapTransport transport,
    required String subject,
    required String projectId,
    required ApexOutgoingFile file,
  }) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) {
      throw const ApexTransferException(ApexTransferErrorCode.sessionExpired);
    }
    final session = await _post('validate', {'accessToken': token});
    if (session['active'] != true) throw const ApexTransferException(ApexTransferErrorCode.sessionExpired);
    if (session['subject'] != subject) throw const ApexTransferException(ApexTransferErrorCode.accountChanged);
    final workspace = await const ApexWorkspaceClient().load(clientId: _clientId, token: token);
    if (!workspace.projects.any((project) => project.id == projectId)) {
      throw const ApexTransferException(ApexTransferErrorCode.projectUnavailable);
    }
    return transport.sendAsset(token: token, projectId: projectId, file: file);
  }

  Future<void> signOut() async {
    final token = await _storage.read(key: _tokenKey);
    if (token != null && token.isNotEmpty) await _post('revoke', {'accessToken': token});
    await _storage.delete(key: _tokenKey);
  }

  Future<Map<String, dynamic>> _post(String operation, Map<String, Object> body) async {
    final request = http.Request('POST', Uri.parse('${AppConfig.apiBaseUrl}/sso/apex/$operation'))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);
    final response = await _client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw const FormatException('Сервер авторизации недоступен');
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) throw const FormatException('Неверный ответ сервера');
    return data;
  }

  Future<bool> signIn() async {
    _cancelled = false;
    final random = Random.secure();
    final verifier = base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final challenge = base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
    final request = await _post('begin', {'codeChallenge': challenge});
    final id = request['authorizationId'];
    final uri = request['uri'];
    final expires = request['expiresIn'];
    final interval = request['interval'];
    if (id is! String ||
        id.isEmpty ||
        uri is! String ||
        Uri.tryParse(uri)?.scheme != 'apex-auth' ||
        expires is! num ||
        expires <= 0 ||
        interval is! num ||
        interval <= 0) {
      throw const FormatException('Неверный ответ Apex');
    }
    if (_cancelled) return false;
    await _channel.invokeMethod<void>('open', uri);
    final deadline = DateTime.now().add(Duration(seconds: expires.toInt().clamp(1, 300)));
    while (!_cancelled && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: interval.toInt().clamp(1, 30)));
      if (_cancelled) return false;
      final response = await _post('exchange', {'authorizationId': id, 'codeVerifier': verifier});
      switch (response['state'] ?? response['status']) {
        case 'pending':
          continue;
        case 'complete':
          final token = response['accessToken'];
          if (token is! String || token.isEmpty) throw const FormatException('Apex не вернул токен');
          final validation = await _post('validate', {'accessToken': token});
          final subject = validation['subject'];
          if (validation['active'] != true || subject is! String || subject.trim().isEmpty) {
            throw const FormatException('Apex не подтвердил учётную запись');
          }
          if (_cancelled) return false;
          await _storage.write(key: _tokenKey, value: token);
          if (_cancelled) return false;
          await _finishApproval();
          return !_cancelled;
        default:
          throw const FormatException('Вход отклонён или срок запроса истёк');
      }
    }
    if (!_cancelled) throw const FormatException('Время ожидания входа истекло');
    return false;
  }

  Future<void> _finishApproval() async {
    try {
      await _channel.invokeMethod<void>('finishApproval');
    } on PlatformException {
      // The verified session is already saved. Returning by Android Back still opens the map.
    } on MissingPluginException {
      // The platform may already have returned.
    }
  }
}
