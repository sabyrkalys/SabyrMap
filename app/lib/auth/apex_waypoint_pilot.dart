import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/io_client.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../landmarks/models/landmark_file.dart';
import '../landmarks/repository/landmark_repository.dart';
import '../landmarks/serialization/landmark_codec.dart';
import 'apex_map_transport.dart';
import 'apex_sign_in.dart';
import 'apex_waypoint_operation.dart';

/// Debug-only exchange using a temporary key provisioned in the private
/// app sandbox on both enrolled test devices.
class ApexWaypointPilot {
  ApexWaypointPilot({
    required this.signIn,
    required this.subject,
    required this.projectId,
    required this.apexBase,
    this.connectAddress,
  });

  final ApexSignIn signIn;
  final String subject;
  final String projectId;
  final Uri apexBase;
  final InternetAddress? connectAddress;

  static const _channel = MethodChannel('sabyrmap/apex_sync_folder');
  static const _storage = FlutterSecureStorage();
  static const _sample = WaypointObject(
    location: LandmarkLocation(longitude: -0.1246, latitude: 51.5009),
    userMetadata: LandmarkMetadata(
      entries: {
        LandmarkMetadata.nameKey: 'Тест обмена Apex',
        LandmarkMetadata.descriptionKey: 'Синтетическая точка для проверки обмена между устройствами.',
        LandmarkMetadata.colorKey: 0xFF00897B,
        LandmarkMetadata.iconKey: 'none',
      },
    ),
  );

  Map<String, Object> get _scope => {'subject': subject, 'projectId': projectId};

  Future<String> send() async {
    final cert = await _channel.invokeMethod<Uint8List>('pilotCertificate', _scope);
    if (cert == null || cert.isEmpty) throw const FormatException('Требуется проверенный сертификат Apex');
    final client = pilotHttpsClient(apexBase, cert, connectAddress: connectAddress);
    try {
      final transport = ApexMapTransport(apexBase: apexBase, client: client);
      final scopeHash = sha256.convert(utf8.encode(jsonEncode([subject, projectId])));
      final pendingKey = 'apex_waypoint_pilot_pending_$scopeHash';
      var ciphertext = await _storage.read(key: pendingKey);
      if (ciphertext == null) {
        final operation = ApexWaypointOperation.fromWaypoint(
          operationId: const Uuid().v4(),
          objectId: const Uuid().v4(),
          projectId: projectId,
          baseRevision: 0,
          waypoint: _sample,
        );
        ciphertext = await _channel.invokeMethod<String>('pilotEncrypt', {..._scope, 'bytes': operation.encode()});
        if (ciphertext == null) throw const FormatException('Не удалось зашифровать точку');
        await _storage.write(key: pendingKey, value: ciphertext);
      }
      return await signIn.sendPilotWaypoint(
        transport: transport,
        subject: subject,
        projectId: projectId,
        ciphertext: ciphertext,
      );
    } finally {
      client.close();
    }
  }

  Future<ApexWaypointOperation?> receive(String messageId) async {
    if (await signIn.activeSubject() != subject) throw const FormatException('Учётная запись Apex изменилась');
    final ciphertext = await _channel.invokeMethod<String>('pilotRead', {..._scope, 'messageId': messageId});
    if (ciphertext == null) return null;
    final bytes = await _channel.invokeMethod<Uint8List>('pilotDecrypt', {..._scope, 'envelope': ciphertext});
    if (bytes == null) throw const FormatException('Не удалось расшифровать сообщение');
    final op = ApexWaypointOperation.decode(bytes, expectedProjectId: projectId);
    if (op.baseRevision != 0 || op.waypoint != _sample) {
      throw const FormatException('В тесте разрешена одна заданная синтетическая точка');
    }
    return op;
  }
}

/// Dial an explicit address while leaving the HTTPS host unchanged for TLS
/// SNI and certificate verification. This client's trust is local to Apex.
IOClient pilotHttpsClient(Uri origin, Uint8List certificate, {InternetAddress? connectAddress}) {
  final context = SecurityContext(withTrustedRoots: false)..setTrustedCertificatesBytes(certificate);
  final client = HttpClient(context: context)..findProxy = (_) => 'DIRECT';
  if (connectAddress != null) {
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (uri.scheme != 'https' ||
          uri.host != origin.host ||
          uri.port != origin.port ||
          proxyHost != null ||
          proxyPort != null) {
        throw const SocketException('Неожиданный адрес Apex');
      }
      final connection = await Socket.startConnect(connectAddress, uri.port);
      Socket? connected;
      final handshake = connection.socket.then((socket) {
        connected = socket;
        return SecureSocket.secure(socket, host: uri.host, context: context);
      });
      return ConnectionTask.fromSocket(handshake, () {
        connection.cancel();
        connected?.destroy();
      });
    };
  }
  return IOClient(client);
}

/// The operation ID is saved atomically in the same file as the marker.
class ApexPilotWaypointImporter {
  const ApexPilotWaypointImporter(this.repository);

  final LandmarkRepository repository;
  static const _operationKey = 'apex_pilot_operation_id';
  static Future<void> _previous = Future<void>.value();

  Future<({bool created, String path})> apply(ApexWaypointOperation operation) {
    final running = _previous.then((_) => _apply(operation));
    _previous = running.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return running;
  }

  Future<({bool created, String path})> _apply(ApexWaypointOperation operation) async {
    if (operation.baseRevision != 0) throw const FormatException('Пилот поддерживает создание одной точки');
    final folder = p.join(repository.storage.paths.landmarks, 'Apex test');
    if (await FileSystemEntity.type(folder, followLinks: false) == FileSystemEntityType.link) {
      throw const FormatException('Некорректная папка тестовых меток');
    }
    final id = operation.objectId;
    final path = p.join(folder, 'apex-$id.wpt');
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      if (type != FileSystemEntityType.file) throw const FormatException('Путь тестовой метки уже занят');
      final existing = await repository.load(path);
      if (existing.type != LandmarkType.waypoint ||
          existing.content.technicalMetadata.entries[_operationKey] != operation.operationId) {
        throw const FormatException('Конфликт идентификаторов тестовой метки');
      }
      await repository.changed([path]);
      return (created: false, path: path);
    }
    final waypoint = operation.waypoint.withTechnicalMetadata(
      LandmarkMetadata(entries: {_operationKey: operation.operationId}),
    );
    await Directory(folder).create(recursive: true);
    await repository.storage.atomicWriteBytes(path, LandmarkCodec.encode(LandmarkFile.of(waypoint)));
    await repository.changed([path]);
    return (created: true, path: path);
  }
}
