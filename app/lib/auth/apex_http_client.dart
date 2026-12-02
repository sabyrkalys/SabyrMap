import 'dart:io';
import 'dart:typed_data';

import 'package:http/io_client.dart';

/// Dial the configured route while preserving the HTTPS name for SNI and TLS.
IOClient apexHttpsClient(Uri origin, Uint8List certificate, {String? connectHost}) {
  final context = SecurityContext(withTrustedRoots: false)..setTrustedCertificatesBytes(certificate);
  final client = HttpClient(context: context)..findProxy = (_) => 'DIRECT';
  if (connectHost != null && connectHost.isNotEmpty) {
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (uri.scheme != 'https' ||
          uri.host != origin.host ||
          uri.port != origin.port ||
          proxyHost != null ||
          proxyPort != null) {
        throw const SocketException('Unexpected Apex origin');
      }
      final connection = await Socket.startConnect(connectHost, uri.port);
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
