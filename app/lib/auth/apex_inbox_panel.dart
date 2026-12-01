import 'package:app/app/landmark_services_provider.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/landmarks/import_export/import/import_request.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'apex_sync_folder.dart';
import 'apex_workspace.dart';

/// Lists delivered files from an authorized personal project.
class ApexInboxPanel extends ConsumerStatefulWidget {
  const ApexInboxPanel({
    super.key,
    required this.subject,
    required this.projects,
    required this.activeSubject,
    required this.onBack,
    this.folder = const ApexSyncFolder(),
  });

  final String subject;
  final List<ApexProject> projects;
  final Future<String?> Function() activeSubject;
  final VoidCallback onBack;
  final ApexSyncFolder folder;

  @override
  ConsumerState<ApexInboxPanel> createState() => _ApexInboxPanelState();
}

class _ApexInboxPanelState extends ConsumerState<ApexInboxPanel> {
  late ApexProject _project = widget.projects.first;
  List<ApexAssetFile> _files = const [];
  final _statuses = <String, String>{};
  bool _truncated = false;
  bool _busy = false;
  String? _message;

  AppLocalizations get _labels => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final reply = await widget.folder.listAssets(widget.subject, _project.id);
      if (!mounted) return;
      setState(() {
        _files = reply.files;
        _truncated = reply.truncated;
      });
    } on Exception {
      if (mounted) setState(() => _message = _labels.apexInboxReadError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import(ApexAssetFile file) async {
    final services = ref.read(landmarkServicesProvider);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final subject = await widget.activeSubject();
      if (!mounted) return;
      if (subject != widget.subject) {
        setState(() => _message = _labels.apexInboxSessionError);
        return;
      }
      final bytes = await widget.folder.readAsset(widget.subject, _project.id, file);
      if (!mounted) return;
      final format = services.formatRegistry.byExtension(p.extension(file.name));
      if (format?.canImport != true) throw const FormatException('Unsupported Apex asset');
      final directory = services.paths.importedLandmarks;
      final options = (await services.importService.defaultOptions(format!)).copyWith(folder: directory);
      final received = await services.importService.importCollectionOnce(
        ImportRequest(bytes: bytes, sourcePath: file.name, format: format, targetFolder: directory, options: options),
        collectionName: file.displayName,
      );
      if (!mounted) return;
      final result = received.result;
      setState(() {
        if (result.success) {
          _statuses[file.name] = received.existingPath == null
              ? _labels.apexInboxImported
              : _labels.apexInboxAlreadyImported;
          _message = result.warnings.isEmpty ? null : result.warnings.take(3).join('\n');
        } else {
          _message = result.errorMessage ?? _labels.apexInboxImportError;
        }
      });
    } on Exception {
      if (mounted) setState(() => _message = _labels.apexInboxImportError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    shrinkWrap: true,
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: _labels.apexInboxBack,
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Text(
                      _labels.apexInboxTitle,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: _labels.apexInboxRefresh,
                    onPressed: _busy ? null : _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              DropdownButton<ApexProject>(
                value: _project,
                isExpanded: true,
                items: [
                  for (final project in widget.projects)
                    DropdownMenuItem(
                      value: project,
                      child: Text(project.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (project) {
                        if (project == null || project == _project) return;
                        _project = project;
                        _files = const [];
                        _truncated = false;
                        _statuses.clear();
                        _refresh();
                      },
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_message case final message?) Text(message),
              if (_truncated) Text(_labels.apexInboxPartial),
              if (!_busy && _message == null && _files.isEmpty) Text(_labels.apexInboxEmpty),
            ],
          ),
        ),
      ),
      SliverList.builder(
        itemCount: _files.length,
        itemBuilder: (_, index) {
          final file = _files[index];
          final status = _statuses[file.name];
          return ListTile(
            key: ValueKey(file.name),
            dense: true,
            title: Text(file.displayName),
            subtitle: status == null ? null : Text(status),
            trailing: IconButton(
              tooltip: _labels.apexInboxImport,
              onPressed: _busy ? null : () => _import(file),
              icon: const Icon(Icons.file_download_outlined),
            ),
            onTap: _busy ? null : () => _import(file),
          );
        },
      ),
    ],
  );
}
