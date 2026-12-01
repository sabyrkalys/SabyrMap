import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'apex_inbox_panel.dart';
import 'apex_sign_in.dart';
import 'apex_waypoint_pilot_panel.dart';
import 'apex_sync_folder.dart';
import 'apex_workspace.dart';
import '../l10n/app_localizations.dart';
import '../waypoints/new_marker/new_marker_sheet.dart';
import '../widgets/quick_entrance.dart';

/// Account entry point. Apex SSO requires a configured application backend.
Future<void> showSignInSheet(BuildContext context, {ApexSignIn Function() createSignIn = ApexSignIn.new}) =>
    showGeneralDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black45,
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation.drive(CurveTween(curve: QuickEntrance.curve)),
        child: child,
      ),
      pageBuilder: (context, _, _) {
        final shortSide = MediaQuery.sizeOf(context).shortestSide;
        return SafeArea(
          minimum: EdgeInsets.symmetric(horizontal: shortSide * .025, vertical: shortSide * .047),
          child: Dialog(
            insetPadding: EdgeInsets.zero,
            backgroundColor: NewMarkerSheet.background,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              key: const Key('sign_in_sheet'),
              width: shortSide * .86,
              child: _SignInContent(createSignIn: createSignIn),
            ),
          ),
        );
      },
    );

class _SignInContent extends StatefulWidget {
  const _SignInContent({required this.createSignIn});

  final ApexSignIn Function() createSignIn;

  @override
  State<_SignInContent> createState() => _SignInContentState();
}

class _SignInContentState extends State<_SignInContent> {
  late final _signIn = widget.createSignIn();
  bool _busy = true;
  bool _complete = false;
  String? _subject;
  bool _folderAvailable = false;
  String? _folderStatus;
  ApexWorkspace? _workspace;
  List<ApexProject>? _inboxProjects;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    try {
      final subject = await _signIn.activeSubject();
      final folderAvailable = subject == null ? false : await const ApexSyncFolder().isAvailable(subject);
      if (mounted) {
        setState(() {
          _subject = subject;
          _complete = subject != null;
          _folderAvailable = folderAvailable;
        });
      }
    } on Exception {
      if (mounted) setState(() => _error = 'Не удалось проверить учётную запись.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _signIn.signOut();
      if (mounted) {
        setState(() {
          _subject = null;
          _complete = false;
          _folderAvailable = false;
          _folderStatus = null;
          _workspace = null;
        });
      }
    } on Exception {
      if (mounted) setState(() => _error = 'Не удалось выйти. Проверьте подключение к Apex.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await _signIn.signIn();
      if (!signedIn || !mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      } else {
        await _checkSession();
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Не удалось открыть Apex');
    } on Exception {
      if (mounted) setState(() => _error = 'Не удалось выполнить вход. Проверьте подключение к серверу Apex.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectFolder() async {
    final subject = _subject;
    if (subject == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selected = await const ApexSyncFolder().select(subject);
      if (mounted && selected) {
        setState(() {
          _folderAvailable = true;
          _folderStatus = null;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Не удалось выбрать папку Apex.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkFolder() async {
    final subject = _subject;
    if (subject == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await const ApexSyncFolder().scan(subject);
      if (mounted) {
        setState(
          () => _folderStatus = result.truncated
              ? 'Проверена часть папки. Найдено файлов: ${result.count}.'
              : 'Найдено зашифрованных файлов: ${result.count}.',
        );
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Не удалось проверить папку Apex.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadWorkspace() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final workspace = await _signIn.loadWorkspace();
      if (mounted) setState(() => _workspace = workspace);
    } on Exception {
      if (mounted) {
        setState(() => _error = 'Не удалось получить отделы и проекты. Проверьте вход в Apex и связь с сервером.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  AppLocalizations get _labels => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  Future<void> _openInbox() async {
    final subject = _subject;
    if (subject == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final current = await _signIn.activeSubject();
      if (!mounted) return;
      if (current != subject) {
        setState(() => _error = _labels.apexInboxSessionError);
        return;
      }
      final workspace = await _signIn.loadWorkspace();
      if (!mounted) return;
      setState(() {
        _workspace = workspace;
        if (workspace.projects.isEmpty) {
          _error = _labels.apexInboxNoProjects;
        } else {
          _inboxProjects = workspace.projects;
        }
      });
    } on Exception {
      if (mounted) setState(() => _error = _labels.apexInboxReadError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _signIn.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Flexible(
        child: _inboxProjects != null
            ? ApexInboxPanel(
                subject: _subject!,
                projects: _inboxProjects!,
                activeSubject: _signIn.activeSubject,
                onBack: () => setState(() => _inboxProjects = null),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Авторизация', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 18),
                    const Text('Войдите через Apex, чтобы подключить учётную запись.'),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('sign_in_apex'),
                      onPressed: _busy ? null : (_complete ? _logout : _start),
                      icon: const Icon(Icons.person_outline),
                      label: Text(_complete ? 'Выйти' : 'Войти через Apex'),
                    ),
                    const SizedBox(height: 8),
                    if (_busy && !_complete) const Text('Проверка учётной записи Apex…'),
                    if (_complete) const Text('Вход выполнен.'),
                    if (_complete) ...[
                      TextButton.icon(
                        key: const Key('apex_workspace_load'),
                        onPressed: _busy ? null : _loadWorkspace,
                        icon: const Icon(Icons.account_tree_outlined),
                        label: const Text('Отделы и проекты Apex'),
                      ),
                      if (_workspace case final workspace?) ...[
                        if (workspace.departments.isEmpty && workspace.projects.isEmpty)
                          const Text('Нет доступных отделов и проектов.'),
                        for (final department in workspace.departments) ...[
                          Text(department.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                          for (final project in department.projects)
                            Padding(padding: const EdgeInsets.only(left: 16), child: Text(project.title)),
                        ],
                        if (workspace.projects.isNotEmpty) const Text('Личные проекты'),
                        for (final project in workspace.projects)
                          Padding(padding: const EdgeInsets.only(left: 16), child: Text(project.title)),
                      ],
                      const SizedBox(height: 12),
                      const Text('Общая папка Apex', style: TextStyle(fontWeight: FontWeight.w600)),
                      const Text('Выберите ту же папку, что указана в настройках Apex.'),
                      TextButton.icon(
                        key: const Key('apex_sync_folder_select'),
                        onPressed: _busy ? null : _selectFolder,
                        icon: const Icon(Icons.folder_open),
                        label: Text(_folderAvailable ? 'Изменить папку' : 'Выбрать папку'),
                      ),
                      if (_folderAvailable)
                        TextButton(
                          key: const Key('apex_sync_folder_scan'),
                          onPressed: _busy ? null : _checkFolder,
                          child: const Text('Проверить папку'),
                        ),
                      if (_folderStatus case final status?) Text(status),
                      if (_folderAvailable)
                        TextButton.icon(
                          key: const Key('apex_inbox_open'),
                          onPressed: _busy ? null : _openInbox,
                          icon: const Icon(Icons.move_to_inbox_outlined),
                          label: Text(_labels.apexInboxTitle),
                        ),
                      if (ApexWaypointPilotPanel.enabled &&
                          _folderAvailable &&
                          (_workspace?.projects.isNotEmpty ?? false))
                        ApexWaypointPilotPanel(signIn: _signIn, subject: _subject!, projects: _workspace!.projects),
                    ],
                    if (_error case final error?) Text(error),
                  ],
                ),
              ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(foregroundColor: NewMarkerSheet.cancelColor),
            child: const Text('ЗАКРЫТЬ'),
          ),
        ),
      ),
    ],
  );
}
