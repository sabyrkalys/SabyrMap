import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'apex_http_client.dart';
import 'apex_map_transport.dart';
import 'apex_outgoing_file.dart';
import 'apex_sign_in.dart';
import 'apex_transfer_error.dart';
import 'apex_workspace.dart';

abstract class ApexAssetSender {
  Future<String?> activeSubject();
  Future<bool> signIn();
  Future<List<ApexProject>> personalProjects();
  Future<void> send(ApexOutgoingFile file, {required String subject, required String projectId});
  void close();
}

class NetworkApexAssetSender implements ApexAssetSender {
  NetworkApexAssetSender({ApexSignIn? signIn, Future<http.Client> Function()? createClient, Uri? origin})
    : _signIn = signIn ?? ApexSignIn(),
      _createClient = createClient ?? _configuredClient,
      _origin = origin ?? Uri.tryParse(AppConfig.apexBaseUrl);

  final ApexSignIn _signIn;
  final Future<http.Client> Function() _createClient;
  final Uri? _origin;
  http.Client? _activeClient;
  bool _closed = false;

  static Future<http.Client> _configuredClient() async {
    final origin = Uri.tryParse(AppConfig.apexBaseUrl);
    if (origin == null || origin.scheme != 'https' || origin.host.isEmpty) {
      throw const ApexTransferException(ApexTransferErrorCode.notConfigured);
    }
    try {
      final certificate = await rootBundle.load(AppConfig.apexCertificateAsset);
      return apexHttpsClient(
        origin,
        certificate.buffer.asUint8List(certificate.offsetInBytes, certificate.lengthInBytes),
        connectHost: AppConfig.apexConnectHost,
      );
    } on FlutterError {
      throw const ApexTransferException(ApexTransferErrorCode.notConfigured);
    } on TlsException {
      throw const ApexTransferException(ApexTransferErrorCode.certificateFailed);
    }
  }

  @override
  Future<String?> activeSubject() => _signIn.activeSubject();
  @override
  Future<bool> signIn() => _signIn.signIn();
  @override
  Future<List<ApexProject>> personalProjects() async => (await _signIn.loadWorkspace()).projects;

  @override
  Future<void> send(ApexOutgoingFile file, {required String subject, required String projectId}) async {
    if (_closed) return;
    final origin = _origin;
    if (origin == null || origin.scheme != 'https' || origin.host.isEmpty) {
      throw const ApexTransferException(ApexTransferErrorCode.notConfigured);
    }
    try {
      final client = await _createClient();
      if (_closed) {
        client.close();
        return;
      }
      _activeClient = client;
      await _signIn.sendAsset(
        transport: ApexMapTransport(apexBase: origin, client: client),
        subject: subject,
        projectId: projectId,
        file: file,
      );
    } on ApexTransferException {
      rethrow;
    } on HandshakeException {
      throw const ApexTransferException(ApexTransferErrorCode.certificateFailed);
    } on TimeoutException {
      throw const ApexTransferException(ApexTransferErrorCode.transportFailed);
    } on Exception {
      throw const ApexTransferException(ApexTransferErrorCode.transportFailed);
    } finally {
      _activeClient?.close();
      _activeClient = null;
    }
  }

  @override
  void close() {
    _closed = true;
    _activeClient?.close();
    _signIn.close();
  }
}
