import 'dart:convert';

import 'package:flutter/services.dart';

class ApexProject {
  const ApexProject({required this.id, required this.title});
  final String id;
  final String title;
}

class ApexDepartment {
  const ApexDepartment({required this.id, required this.title, required this.projects});
  final String id;
  final String title;
  final List<ApexProject> projects;
}

class ApexWorkspace {
  const ApexWorkspace({required this.departments, required this.projects});
  final List<ApexDepartment> departments;
  final List<ApexProject> projects;

  static ApexWorkspace parse(String response) {
    final json = jsonDecode(response);
    if (json is! Map<String, dynamic> || json['ok'] != true || json['departments'] is! List || json['projects'] is! List) {
      throw const FormatException('Не удалось получить отделы и проекты Apex');
    }
    String field(Map value, String key) {
      final v = value[key];
      if (v is! String || v.trim().isEmpty || v.length > 1000) throw const FormatException('Неверные данные Apex');
      return v;
    }
    List<ApexProject> projects(Object? value) {
      if (value is! List || value.length > 10000) throw const FormatException('Неверные проекты Apex');
      return [for (final p in value)
        if (p is Map) ApexProject(id: field(p, 'id'), title: field(p, 'title'))
        else throw const FormatException('Неверный проект Apex')];
    }
    final rawDepartments = json['departments'] as List;
    if (rawDepartments.length > 10000) throw const FormatException('Слишком много отделов Apex');
    return ApexWorkspace(
      departments: [for (final d in rawDepartments)
        if (d is Map) ApexDepartment(id: field(d, 'id'), title: field(d, 'title'), projects: projects(d['projects']))
        else throw const FormatException('Неверный отдел Apex')],
      projects: projects(json['projects']),
    );
  }
}

class ApexWorkspaceClient {
  const ApexWorkspaceClient({MethodChannel channel = const MethodChannel('sabyrmap/apex_workspace')}) : _channel = channel;
  final MethodChannel _channel;

  Future<ApexWorkspace> load({required String clientId, required String token}) async {
    if (clientId.isEmpty || token.isEmpty) throw const FormatException('Не настроен вход через Apex');
    final request = jsonEncode({'clientId': clientId, 'accessToken': token});
    if (utf8.encode(request).length > 4096) throw const FormatException('Слишком большой запрос к Apex');
    final response = await _channel.invokeMethod<String>('load', {'request': request});
    if (response == null || utf8.encode(response).length > 384 * 1024) {
      throw const FormatException('Неверный ответ Apex');
    }
    return ApexWorkspace.parse(response);
  }
}
