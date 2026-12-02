import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../explorer/landmark_file_dialog.dart';
import '../l10n/app_localizations.dart';
import 'apex_asset_sender.dart';
import 'apex_outgoing_file.dart';
import 'apex_transfer_error.dart';
import 'apex_workspace.dart';

typedef ApexExportReader = Future<ApexOutgoingFile> Function(String path, {String? contentUri});

Future<void> showApexSendSheet(BuildContext context, {required String path, String? contentUri}) =>
    showLandmarkFileDialog<void>(context, (_) => ApexSendSheet(path: path, contentUri: contentUri));

class ApexSendSheet extends StatefulWidget {
  const ApexSendSheet({
    super.key,
    required this.path,
    this.contentUri,
    this.createSender,
    this.readFile = ApexOutgoingFile.read,
  });

  final String path;
  final String? contentUri;
  final ApexAssetSender Function()? createSender;
  final ApexExportReader readFile;

  @override
  State<ApexSendSheet> createState() => _ApexSendSheetState();
}

class _ApexSendSheetState extends State<ApexSendSheet> {
  late final _sender = widget.createSender?.call() ?? NetworkApexAssetSender();
  ApexOutgoingFile? _file;
  String? _subject;
  String? _projectId;
  List<ApexProject> _projects = const [];
  ApexTransferErrorCode? _error;
  bool _busy = false;
  bool _sending = false;
  bool _needsSignIn = false;
  bool _queued = false;

  AppLocalizations get _labels => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  void _failure(Object error) {
    if (!mounted) return;
    setState(() {
      _error = error is ApexTransferException ? error.code : ApexTransferErrorCode.transportFailed;
      if (_error == ApexTransferErrorCode.sessionExpired || _error == ApexTransferErrorCode.accountChanged) {
        _needsSignIn = true;
      }
      if (_error == ApexTransferErrorCode.projectUnavailable) {
        _projects = const [];
        _projectId = null;
      }
    });
  }

  Future<void> _loadSession() async {
    final subject = await _sender.activeSubject();
    if (!mounted) return;
    if (subject == null) {
      setState(() => _needsSignIn = true);
      return;
    }
    final projects = await _sender.personalProjects();
    if (!mounted) return;
    final changed = _subject != null && _subject != subject;
    setState(() {
      _needsSignIn = false;
      if (changed || !projects.any((project) => project.id == _projectId)) _projectId = null;
      if (_projectId == null && projects.length == 1 && !changed) _projectId = projects.single.id;
      _subject = subject;
      _projects = projects;
      _error = changed ? ApexTransferErrorCode.accountChanged : null;
    });
  }

  Future<void> _prepare() async {
    if (_busy || _queued) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _file ??= await widget.readFile(widget.path, contentUri: widget.contentUri);
      if (mounted) await _loadSession();
    } on Exception catch (error) {
      _failure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await _sender.signIn();
      if (!mounted) return;
      if (signedIn) {
        await _loadSession();
      } else {
        setState(() => _error = ApexTransferErrorCode.signInCancelled);
      }
    } on Exception catch (error) {
      _failure(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final file = _file;
    final subject = _subject;
    final project = _projectId;
    if (_busy || _queued || file == null || subject == null || project == null) return;
    setState(() {
      _busy = true;
      _sending = true;
      _error = null;
    });
    try {
      await _sender.send(file, subject: subject, projectId: project);
      if (mounted) setState(() => _queued = true);
    } on Exception catch (error) {
      _failure(error);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _sending = false;
        });
      }
    }
  }

  String _errorText(ApexTransferErrorCode error) => switch (error) {
    ApexTransferErrorCode.fileTooLarge => _labels.apexSendFileTooLarge,
    ApexTransferErrorCode.invalidFileName => _labels.apexSendInvalidName,
    ApexTransferErrorCode.fileUnavailable => _labels.apexSendFileUnavailable,
    ApexTransferErrorCode.sessionExpired => _labels.apexSendSessionExpired,
    ApexTransferErrorCode.accountChanged => _labels.apexSendAccountChanged,
    ApexTransferErrorCode.projectUnavailable => _labels.apexSendProjectUnavailable,
    ApexTransferErrorCode.notConfigured => _labels.apexSendNotConfigured,
    ApexTransferErrorCode.transportFailed => _labels.apexSendTransportFailed,
    ApexTransferErrorCode.invalidAcknowledgement => _labels.apexSendInvalidAcknowledgement,
    ApexTransferErrorCode.certificateFailed => _labels.apexSendCertificateFailed,
    ApexTransferErrorCode.signInCancelled => _labels.apexSendSignInCancelled,
  };

  @override
  void dispose() {
    _sender.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final permanentError =
        _error == ApexTransferErrorCode.fileTooLarge ||
        _error == ApexTransferErrorCode.invalidFileName ||
        _error == ApexTransferErrorCode.notConfigured;
    return PopScope(
      canPop: !_sending,
      child: LandmarkFileDialog(
        key: const Key('apex_send_sheet'),
        title: _labels.apexSendTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_file?.name ?? p.basename(widget.path)),
            if (_file case final file?) Text(_labels.apexSendFileSize(file.bytes.length)),
            const SizedBox(height: 12),
            if (!_needsSignIn && _projects.isNotEmpty)
              DropdownButtonFormField<String>(
                key: const Key('apex_send_project'),
                initialValue: _projectId,
                isExpanded: true,
                decoration: InputDecoration(labelText: _labels.apexSendProject),
                items: [
                  for (final project in _projects) DropdownMenuItem(value: project.id, child: Text(project.title)),
                ],
                onChanged: _busy || _queued ? null : (id) => setState(() => _projectId = id),
              ),
            if (_busy) ...[
              const LinearProgressIndicator(),
              Text(_sending ? _labels.apexSendInProgress : _labels.apexSendChecking),
            ],
            if (_error case final error?) Semantics(liveRegion: true, child: Text(_errorText(error))),
            if (!_busy && !_needsSignIn && _file != null && _projects.isEmpty && _error == null)
              Text(_labels.apexInboxNoProjects),
            if (_queued) ...[
              Semantics(liveRegion: true, child: Text(_labels.apexSendQueued)),
              Text(_labels.apexSendQueuedHint),
            ],
          ],
        ),
        actions: [
          if (_needsSignIn && !_queued)
            TextButton(
              key: const Key('apex_send_sign_in'),
              onPressed: _busy ? null : _signIn,
              child: Text(_labels.apexSendLogin),
            )
          else if (!_queued && !permanentError)
            TextButton(
              key: const Key('apex_send_submit'),
              onPressed: _busy
                  ? null
                  : (_file == null || _subject == null || _projects.isEmpty)
                  ? _prepare
                  : _projectId == null
                  ? null
                  : _send,
              child: Text(
                !_busy && _subject != null && _projects.isEmpty
                    ? _labels.apexInboxRefresh
                    : _error == null
                    ? _labels.apexSendAction
                    : _labels.apexSendRetry,
              ),
            ),
          TextButton(
            key: const Key('apex_send_close'),
            onPressed: _sending ? null : () => Navigator.of(context).pop(),
            child: Text(_labels.apexSendClose),
          ),
        ],
      ),
    );
  }
}
