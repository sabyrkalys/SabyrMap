import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../exceptions/folder_exception.dart';
import '../../../explorer/explorer_create_sheet.dart';
import '../../../format_bytes.dart';
import '../../../landmarks/repository/file_naming.dart';
import '../../../landmarks/services/folder_service.dart';
import '../../../share/landmark_documents.dart';
import '../../../share/document_import_classifier.dart';

final mapDownloadsDirectoryProvider = FutureProvider<String?>((ref) async {
  try {
    return Platform.isAndroid ? await LandmarkDocuments.downloadsDirectory() : (await getDownloadsDirectory())?.path;
  } on Exception {
    return null;
  }
});

typedef _Contents = ({List<Directory> folders, List<File> files});

class DownloadsBrowser extends StatefulWidget {
  const DownloadsBrowser({
    super.key,
    required this.path,
    required this.classifier,
    required this.folders,
    required this.onFolder,
    required this.onImport,
    required this.onFile,
    required this.onHelp,
    required this.onOpenFiles,
  });

  final String path;
  final DocumentImportClassifier classifier;
  final FolderService folders;
  final ValueChanged<String> onFolder;
  final VoidCallback onImport;
  final ValueChanged<String> onFile;
  final VoidCallback onHelp;
  final VoidCallback onOpenFiles;

  @override
  State<DownloadsBrowser> createState() => _DownloadsBrowserState();
}

class _DownloadsBrowserState extends State<DownloadsBrowser> {
  late Future<_Contents> _contents = _read(Directory(widget.path));
  late final AppLifecycleListener _lifecycle;
  final _folderContents = <String, Future<_Contents>>{};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _reload);
  }

  @override
  void didUpdateWidget(DownloadsBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _folderContents.clear();
      _contents = _read(Directory(widget.path));
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<_Contents> _read(Directory directory) async {
    final folders = <Directory>[];
    final files = <File>[];
    await for (final entry in directory.list(followLinks: false)) {
      final name = p.basename(entry.path);
      if (name.startsWith('.')) continue;
      if (entry is Directory) folders.add(entry);
      if (entry is File && widget.classifier.supportsFilename(name)) files.add(entry);
    }
    int byName(FileSystemEntity a, FileSystemEntity b) => p.basename(a.path).compareTo(p.basename(b.path));
    return (folders: folders..sort(byName), files: files..sort(byName));
  }

  Future<void> _reload() async {
    setState(() {
      _folderContents.clear();
      _contents = _read(Directory(widget.path));
    });
    try {
      await _contents;
    } on FileSystemException {
      // The list reports the failure.
    }
  }

  Future<void> _createFolder() async {
    final parent = widget.path;
    final name = await showFolderCreation(context);
    if (!mounted || name == null || widget.path != parent) return;
    try {
      final safe = name.isEmpty ? name : FileNaming.exportBasename(FileNaming.baseFromName(name));
      final path = await widget.folders.createSubfolder(parent, safe, allowAutomaticName: true);
      if (mounted && widget.path == parent) widget.onFolder(path);
    } on FolderException catch (error) {
      _message(error.message);
    } on Exception {
      _message(
        'Android ограничил запись в эту папку',
        action: SnackBarAction(label: 'Файлы', onPressed: widget.onOpenFiles),
      );
    }
  }

  void _message(String text, {SnackBarAction? action}) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Widget _folder(Directory directory) => ListTile(
    key: ValueKey(directory.path),
    leading: const Icon(Icons.folder_outlined),
    title: Text(p.basename(directory.path)),
    subtitle: FutureBuilder<_Contents>(
      future: _folderContents.putIfAbsent(directory.path, () => _read(directory)),
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return snapshot.hasError ? const Text('Доступ ограничен') : const SizedBox.shrink();
        return Text('Папок: ${data.folders.length} · Файлов: ${data.files.length}');
      },
    ),
    onTap: () => widget.onFolder(directory.path),
  );

  Widget _file(File file) => ListTile(
    key: ValueKey(file.path),
    leading: const Icon(Icons.map_outlined),
    title: Text(p.basename(file.path)),
    subtitle: FutureBuilder<int>(
      future: file.length(),
      builder: (context, snapshot) => snapshot.hasData ? Text(formatBytes(snapshot.data!)) : const SizedBox.shrink(),
    ),
    onTap: () => widget.onFile(file.path),
  );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: FutureBuilder<_Contents>(
          future: _contents,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final folders = snapshot.data?.folders ?? const [];
            final files = snapshot.data?.files ?? const [];
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                key: PageStorageKey(widget.path),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 88),
                children: [
                  for (final directory in folders) _folder(directory),
                  for (final file in files) _file(file),
                  if (folders.isEmpty && files.isEmpty)
                    ListTile(title: Text(snapshot.hasError ? 'Не удалось прочитать папку' : 'Нет файлов для импорта')),
                  Center(
                    child: TextButton.icon(
                      onPressed: widget.onHelp,
                      icon: const Icon(Icons.info_outline, size: 18),
                      label: const Text('Некоторые файлы могут не отображаться'),
                    ),
                  ),
                  Center(
                    child: OutlinedButton.icon(
                      key: const Key('mediafile_import_button'),
                      onPressed: widget.onImport,
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('Импортировать…'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      Positioned(
        right: 16,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 16,
        child: FloatingActionButton(
          key: const Key('downloads_create_folder'),
          tooltip: 'Создать папку',
          onPressed: _createFolder,
          child: const Icon(Icons.add),
        ),
      ),
    ],
  );
}
