import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../app/landmark_services_provider.dart';
import '../map/map_focus.dart';
import 'apex_sign_in.dart';
import 'apex_waypoint_pilot.dart';
import 'apex_workspace.dart';

class ApexWaypointPilotPanel extends ConsumerStatefulWidget {
  const ApexWaypointPilotPanel({super.key, required this.signIn, required this.subject, required this.projects});

  final ApexSignIn signIn;
  final String subject;
  final List<ApexProject> projects;

  static const _apexBase = String.fromEnvironment('APEX_PILOT_BASE_URL');
  static const _connectIp = String.fromEnvironment('APEX_PILOT_CONNECT_IP');
  static const enabled = kDebugMode && _apexBase != '';

  @override
  ConsumerState<ApexWaypointPilotPanel> createState() => _ApexWaypointPilotPanelState();
}

class _ApexWaypointPilotPanelState extends ConsumerState<ApexWaypointPilotPanel> {
  final _messageId = TextEditingController();
  String? _projectId;
  String? _status;
  LatLng? _point;
  bool _busy = false;

  @override
  void dispose() {
    _messageId.dispose();
    super.dispose();
  }

  Future<void> _run({required bool send}) async {
    final projectId = _projectId;
    if (_busy || projectId == null) return;
    final pilot = ApexWaypointPilot(
      signIn: widget.signIn,
      subject: widget.subject,
      projectId: projectId,
      apexBase: Uri.parse(ApexWaypointPilotPanel._apexBase),
      connectAddress: InternetAddress.tryParse(ApexWaypointPilotPanel._connectIp),
    );
    setState(() {
      _busy = true;
      _status = null;
      _point = null;
    });
    try {
      if (send) {
        final id = await pilot.send();
        if (!mounted) return;
        _messageId.text = id;
        setState(() => _status = 'Apex поставил тестовое сообщение в очередь.');
      } else {
        final id = _messageId.text.trim();
        if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) {
          throw const FormatException('Укажите ID сообщения из отправки');
        }
        final op = await pilot.receive(id);
        if (!mounted) return;
        if (op == null) {
          setState(() => _status = 'Apex ещё не записал этот файл в общую папку.');
          return;
        }
        final services = ref.read(landmarkServicesProvider);
        final result = await ApexPilotWaypointImporter(services.repository).apply(op);
        if (!mounted) return;
        services.onScreen.show(result.path);
        setState(() {
          _point = LatLng(op.waypoint.location.latitude, op.waypoint.location.longitude);
          _status = result.created ? 'Тестовая точка импортирована.' : 'Тестовая точка уже была импортирована.';
        });
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _status = error.message ?? 'Не удалось обработать сообщение Apex.');
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on Exception {
      if (mounted) setState(() => _status = 'Тест Apex не завершён. Проверьте соединение и сертификат.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ApexWaypointPilotPanel.enabled) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Text('Тест обмена Apex', style: TextStyle(fontWeight: FontWeight.w600)),
        DropdownButton<String>(
          isExpanded: true,
          hint: const Text('Личный проект для теста'),
          value: widget.projects.any((project) => project.id == _projectId) ? _projectId : null,
          items: [
            for (final project in widget.projects)
              DropdownMenuItem(
                value: project.id,
                child: Text(project.title, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _busy
              ? null
              : (id) => setState(() {
                  _projectId = id;
                  _status = null;
                  _point = null;
                }),
        ),
        TextButton(
          onPressed: _busy || _projectId == null ? null : () => _run(send: true),
          child: const Text('Отправить тестовую точку'),
        ),
        TextField(
          controller: _messageId,
          enabled: !_busy,
          decoration: const InputDecoration(labelText: 'ID тестового сообщения'),
        ),
        TextButton(
          onPressed: _busy || _projectId == null ? null : () => _run(send: false),
          child: const Text('Получить тестовую точку'),
        ),
        if (_status case final status?) Text(status),
        if (_point case final point?)
          TextButton(
            onPressed: () {
              ref.read(mapFocusProvider.notifier).focus(point);
              Navigator.of(context).pop();
            },
            child: const Text('Показать тестовую точку'),
          ),
      ],
    );
  }
}
