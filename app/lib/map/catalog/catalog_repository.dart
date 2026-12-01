import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../config.dart';
import '../../mediafile/mediafile_folder_service.dart';
import '../../mediafile/mediafile_subfolders.dart';
import '../../share/landmark_documents.dart';
import '../../storage/workspace_media_root.dart';
import '../../storage/storage_paths.dart';
import '../transfer/workspace_orthophoto_import.dart';
import '../models/map_models.dart';
import '../transfer/map_file_transfer.dart';

/// Disk size of an installed map and, for a region downloaded from our
/// server, the catalog map it was cut from (manifest.json `map_id`).
class LocalMapInfo {
  const LocalMapInfo({
    required this.sizeBytes,
    this.originSourceId,
    this.createdAt,
    this.bbox,
    this.maxZoom,
    this.path,
    this.files = const [],
    this.exchangePath,
  });

  final int sizeBytes;

  /// The map's file, or its region folder.
  final String? path;

  /// Names of its files: the file itself, or the folder's top-level files.
  final List<String> files;
  /// A standalone file that can be installed on another device.
  final String? exchangePath;
  final String? originSourceId;

  /// From the region's manifest.json; null for plain files.
  final DateTime? createdAt;

  /// [west, south, east, north].
  final List<double>? bbox;
  final int? maxZoom;
}

class CatalogException implements Exception {
  const CatalogException(this.message);

  final String message;

  @override
  String toString() => 'CatalogException: $message';
}

/// Style URLs the user added with «+»; kept on the device.
abstract class UserSourcesStore {
  Future<List<MapSource>> load();
  Future<void> save(List<MapSource> sources);
}

class SecureUserSourcesStore implements UserSourcesStore {
  SecureUserSourcesStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const String storageKey = 'user_map_sources';

  final FlutterSecureStorage _storage;

  @override
  Future<List<MapSource>> load() async {
    final raw = await _storage.read(key: storageKey);
    if (raw == null) return [];
    try {
      return [for (final s in jsonDecode(raw) as List<dynamic>) MapSource.fromJson(s as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> save(List<MapSource> sources) =>
      _storage.write(key: storageKey, value: jsonEncode([for (final s in sources) s.toJson()]));
}

/// The list of map providers and their sources: the catalog bundled in
/// assets (or a newer one fetched with [refreshFromUrl]), plus the user's
/// local files from mediafile/maps (.mbtiles, .json styles) and style URLs
/// the user added — the last two under «Установленные карты».
class CatalogRepository {
  CatalogRepository({
    MediaFileFolderService? mapsFolder,
    MediaFileFolderService? orthophotoFolder,
    MediaFileFolderService? sharedOrthophotoFolder,
    MediaFileFolderService? workspaceOrthophotoFolder,
    Future<List<String>> Function()? normalizeWorkspaceOrthophotos,
    http.Client? httpClient,
    AssetBundle? bundle,
    UserSourcesStore? userSources,
    FileSystem? fileSystem,
    String? mapServerBaseUrl,
    this.catalogUrl,
    this.hiddenProviderIds = AppConfig.hiddenMapProviders,
  })  : _mapsFolder = mapsFolder ?? MediaFileFolderService(subfolder: kMapsSubfolder),
        _orthophotoFolder = orthophotoFolder ?? MediaFileFolderService(subfolder: kOrthophotoSubfolder),
        _sharedOrthophotoFolder = sharedOrthophotoFolder,
        _workspaceOrthophotoFolder = workspaceOrthophotoFolder,
        _normalizeWorkspaceOrthophotos = normalizeWorkspaceOrthophotos,
        _http = httpClient ?? http.Client(),
        _bundle = bundle ?? rootBundle,
        _userSources = userSources ?? SecureUserSourcesStore(),
        _fileSystem = fileSystem ?? const LocalFileSystem(),
        _mapServerBaseUrl = mapServerBaseUrl ?? AppConfig.mapServerBaseUrl;

  static const String builtinAsset = 'assets/maps/builtin_catalog.json';
  static const String localProviderId = 'local';

  /// Orthophotos from mediafile/orthophoto, «Ортофотопланы».
  static const String orthophotoProviderId = 'orthophoto';

  /// Id prefix of an orthophoto [MapSource].
  static const String orthophotoPrefix = 'ortho-';
  static const String serverProviderId = 'server';
  static const String serverHybridSourceId = 'server-hybrid-day';
  static const String serverSatelliteSourceId = 'server-satellite';

  /// Base map shown when the user has not chosen one yet (or the saved one
  /// is gone from the catalog): plain satellite, with roads/schemes left for
  /// the user to add themselves as overlays.
  static const String defaultBaseSourceId = serverSatelliteSourceId;

  final MediaFileFolderService _mapsFolder;
  final MediaFileFolderService _orthophotoFolder;
  final MediaFileFolderService? _sharedOrthophotoFolder;
  final MediaFileFolderService? _workspaceOrthophotoFolder;
  final Future<List<String>> Function()? _normalizeWorkspaceOrthophotos;
  final http.Client _http;
  final AssetBundle _bundle;
  final UserSourcesStore _userSources;
  final FileSystem _fileSystem;
  final String _mapServerBaseUrl;

  /// Our server's catalog (GET /maps), fetched in the background when the
  /// catalog is first loaded; null = no automatic refresh (tests).
  final Uri? catalogUrl;

  /// Providers left out of [load] (see AppConfig.hiddenMapProviders).
  final Set<String> hiddenProviderIds;

  /// Set by a successful [refreshFromUrl]; replaces the built-in providers
  /// with the same ids.
  List<MapProvider>? _remote;

  static List<MapProvider> parse(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (e) {
      throw CatalogException('Каталог карт повреждён: ${e.message}');
    }
    if (decoded is! Map<String, dynamic> || decoded['providers'] is! List) {
      throw const CatalogException('Каталог карт повреждён: нет списка providers');
    }
    try {
      return [
        for (final p in decoded['providers'] as List<dynamic>) MapProvider.fromJson(p as Map<String, dynamic>),
      ];
    } on FormatException catch (e) {
      throw CatalogException('Каталог карт повреждён: ${e.message}');
    } on TypeError catch (e) {
      throw CatalogException('Каталог карт повреждён: $e');
    }
  }

  Future<List<MapProvider>> loadBuiltin() async => parse(await _bundle.loadString(builtinAsset));

  /// Our own tile server («Сервер карт») as the app knows it without the
  /// server's catalog: same ids as GET /maps, so a saved choice still works
  /// offline or before the catalog arrives. Styles are published by the
  /// server (tools/build/publish_styles.sh) and served by Martin.
  MapProvider _serverProvider() {
    final base = _mapServerBaseUrl;
    MapSource style(String id, String name, String style) => MapSource(
          id: id,
          name: name,
          styleUrl: '$base/style/$style',
          format: TileFormat.vector,
          storageMode: StorageMode.onlineCache,
          minZoom: 0,
          maxZoom: 20,
          // Слоем гибрид ложится целиком, со спутником.
          canBeOverlay: true,
          downloadable: true,
        );
    return MapProvider(
      id: serverProviderId,
      name: 'Сервер карт',
      sources: [
        style('server-hybrid-day-nobuildings', 'Гибрид', 'hybrid-day-nobuildings'),
        MapSource(
          id: serverSatelliteSourceId,
          name: 'Спутник',
          tileUrlTemplate: '$base/satellite/{z}/{x}/{y}',
          format: TileFormat.raster,
          storageMode: StorageMode.onlineCache,
          minZoom: 0,
          maxZoom: 17,
          canBeOverlay: true,
          downloadable: true,
        ),
      ],
    );
  }

  /// Карты-слои нашего сервера: дороги Яндекса z0–17 с названиями улиц из
  /// OSM (стиль roads) — только слоем поверх карты, в группе «Яндекс».
  /// Встроенная копия на случай, когда каталог сервера ещё не пришёл; тот
  /// же провайдер из каталога сервера её заменяет.
  static const String roadsProviderId = 'server-layers';
  static const String roadsSourceId = 'server-roads';

  MapProvider _layersProvider() => MapProvider(
        id: roadsProviderId,
        name: 'Яндекс',
        sources: [
          MapSource(
            id: roadsSourceId,
            name: 'Яндекс дороги (слой)',
            styleUrl: '$_mapServerBaseUrl/style/roads',
            format: TileFormat.vector,
            storageMode: StorageMode.onlineCache,
            minZoom: 0,
            maxZoom: 17,
            canBeOverlay: true,
            defaultOpacity: 1,
            extraParams: const {'overlayOnly': 'true'},
          ),
        ],
      );

  /// The server's providers (or the built-in «Сервер карт» until its
  /// catalog arrived), the other built-in providers, then «Установленные
  /// карты» when mediafile/maps has files.
  Future<List<MapProvider>> load() async {
    final remote = _remote ?? const <MapProvider>[];
    final remoteIds = {for (final p in remote) p.id};
    final providers = [
      if (!remoteIds.contains(serverProviderId)) _serverProvider(),
      for (final p in [...remote, ...(await loadBuiltin()).where((p) => !remoteIds.contains(p.id))])
        if (!hiddenProviderIds.contains(p.id)) p,
      if (!remoteIds.contains(roadsProviderId)) _layersProvider(),
    ];
    final local = [...await _localSources(), ...await _userSources.load()];
    final orthophotos = await _orthophotoSources();
    return [
      ...providers,
      if (local.isNotEmpty) MapProvider(id: localProviderId, name: 'Установленные карты', sources: local),
      if (orthophotos.isNotEmpty) MapProvider(id: orthophotoProviderId, name: 'Ортофотопланы', sources: orthophotos),
    ];
  }

  /// Fetches a catalog JSON from [url]. On success its providers replace the
  /// built-in ones with the same ids for later [load]s; on any failure the
  /// current catalog stays and a [CatalogException] is thrown.
  Future<List<MapProvider>> refreshFromUrl(Uri url) async {
    final http.Response response;
    try {
      response = await _http.get(url);
    } catch (e) {
      throw CatalogException('Не удалось загрузить каталог карт: $e');
    }
    if (response.statusCode != 200) {
      throw CatalogException('Не удалось загрузить каталог карт: HTTP ${response.statusCode}');
    }
    final providers = parse(utf8.decode(response.bodyBytes));
    _remote = providers;
    return providers;
  }

  /// Adds a vector style by URL («+» → Style URL).
  Future<MapSource> addStyleUrl({required String name, required String url}) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      throw const CatalogException('Нужна ссылка вида https://…');
    }
    final source = MapSource(
      id: 'user-url-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim().isEmpty ? uri.host : name.trim(),
      styleUrl: uri.toString(),
      format: TileFormat.vector,
      storageMode: StorageMode.onlineCache,
    );
    await _userSources.save([...await _userSources.load(), source]);
    return source;
  }

  Future<void> removeUserSource(String id) async =>
      _userSources.save([for (final s in await _userSources.load()) if (s.id != id) s]);

  /// Copies a MapLibre style JSON file into mediafile/maps («+» → JSON-файл).
  Future<void> importStyleFile(String path) async {
    final String content;
    try {
      content = await _fileSystem.file(path).readAsString();
    } catch (e) {
      throw CatalogException('Не удалось прочитать файл: $e');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException {
      decoded = null;
    }
    if (decoded is! Map<String, dynamic> || decoded['version'] == null || decoded['layers'] is! List) {
      throw const CatalogException('Файл не похож на стиль MapLibre');
    }
    await _mapsFolder.importFile(path);
  }

  static const String localRegionPrefix = 'local-dir-';

  Future<List<InstalledMapFile>> importMapFile(
    String path, String name, {String? originalPath, bool temporary = false}
  ) async => MapFileTransfer.install(
    mapsDirectory: (await _mapsFolder.directory()).path,
    path: path,
    displayFilename: name,
    originalPath: originalPath,
    temporary: temporary,
  );

  Future<List<InstalledMapFile>> _installedFiles(Directory directory) async {
    try {
      return await MapFileTransfer.read(directory.path);
    } catch (_) {
      // An unreadable imported file must not block the rest of the catalog.
      return const [];
    }
  }

  bool _isImportDirectory(Directory directory) =>
      directory.basename.startsWith(MapFileTransfer.installedPrefix) &&
      directory.childFile(MapFileTransfer.manifestFilename).existsSync();

  /// Deletes an offline region folder (a [localRegionPrefix] source).
  Future<List<Directory>> _mapDirectories() async {
    final directories = await _mapsFolder.listDirectories();
    if (!StoragePaths.workspaceActive) return directories;
    return [
      ...directories.where((dir) => dir.basename != 'regions' && dir.basename != kOrthophotoSubfolder),
      ...await _mapsFolder.child('regions').listDirectories(),
    ];
  }

  Future<void> deleteLocalRegion(String sourceId) async {
    if (!sourceId.startsWith(localRegionPrefix)) return;
    final name = sourceId.substring(localRegionPrefix.length);
    final dirs = await _mapDirectories();
    final region = dirs.where((dir) => dir.basename == name && !_isImportDirectory(dir)).firstOrNull;
    if (region != null) await region.delete(recursive: true);
  }

  /// An offline region folder (downloaded from our server): style.json +
  /// MBTiles is one vector map; MBTiles alone is a raster map. Folders still
  /// downloading (no style yet, only .part files) are skipped.
  Future<MapSource?> _regionSource(Directory dir) async {
    final name = dir.basename;
    String? attribution;
    final manifest = dir.childFile('manifest.json');
    if (manifest.existsSync()) {
      try {
        attribution = (jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>)['attribution'] as String?;
      } catch (_) {}
    }
    final style = dir.childFile('style.json');
    if (style.existsSync()) {
      return MapSource(
        id: '$localRegionPrefix$name',
        name: name,
        styleUrl: await style.readAsString(),
        format: TileFormat.vector,
        storageMode: StorageMode.offlineRegion,
        attribution: attribution,
      );
    }
    if (dir.childFile('style.zip').existsSync() || dir.childFile('style.zip.part').existsSync()) return null;
    final tiles = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.mbtiles')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (tiles.isEmpty) return null;
    return MapSource(
      id: '$localRegionPrefix$name',
      name: name,
      tileUrlTemplate: 'mbtiles://${tiles.first.path}',
      format: TileFormat.raster,
      storageMode: StorageMode.offlineRegion,
      attribution: attribution,
      canBeOverlay: true,
    );
  }

  /// [LocalMapInfo] of each file and region folder in mediafile/maps, by
  /// the id its [MapSource] gets in [load].
  Future<Map<String, LocalMapInfo>> localMapInfo() async {
    final info = <String, LocalMapInfo>{};
    for (final dir in await _mapDirectories()) {
      if (dir.basename.startsWith(MapFileTransfer.stagingPrefix)) continue;
      if (_isImportDirectory(dir)) {
        for (final file in await _installedFiles(dir)) {
          info[file.source.id] = LocalMapInfo(
            sizeBytes: file.size, path: file.path, files: [_fileSystem.path.basename(file.path)],
            exchangePath: file.path, bbox: file.bounds, maxZoom: file.source.image == null ? file.source.maxZoom : null,
          );
        }
        continue;
      }
      var size = 0;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File) size += entity.lengthSync();
      }
      Map<String, dynamic> manifest = const {};
      final manifestFile = dir.childFile('manifest.json');
      if (manifestFile.existsSync()) {
        try {
          manifest = jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
        } catch (_) {}
      }
      final bbox = manifest['bbox'];
      final files = dir.listSync().whereType<File>().toList();
      final tiles = files.where((f) => f.basename.toLowerCase().endsWith('.mbtiles')).toList();
      info['$localRegionPrefix${dir.basename}'] = LocalMapInfo(
        sizeBytes: size,
        originSourceId: manifest['map_id'] as String?,
        createdAt: DateTime.tryParse('${manifest['created_at']}'),
        bbox: bbox is List && bbox.length == 4 ? [for (final v in bbox) (v as num).toDouble()] : null,
        maxZoom: (manifest['max_zoom'] as num?)?.toInt(),
        path: dir.path,
        files: [for (final f in files) f.basename]..sort(),
        exchangePath: !dir.childFile('style.json').existsSync() && tiles.length == 1 ? tiles.single.path : null,
      );
    }
    for (final entry in await _mapsFolder.list()) {
      final name = entry.fileName.toLowerCase();
      info['local-${entry.fileName}'] = LocalMapInfo(
        sizeBytes: entry.sizeBytes, path: entry.path, files: [entry.fileName],
        exchangePath: name.endsWith('.mbtiles') || name.endsWith('.json') ? entry.path : null,
      );
    }
    for (final record in (await orthophotoFiles()).entries) {
      final entry = record.value;
      info[record.key] = LocalMapInfo(sizeBytes: entry.sizeBytes, path: entry.path, files: [entry.fileName]);
    }
    return info;
  }

  /// Shared orthophotos and the files already installed in older versions.
  Future<Map<String, MediaFileEntry>> orthophotoFiles() async {
    final files = <String, MediaFileEntry>{};
    Future<void> readFolder(MediaFileFolderService folder, String prefix) async {
      try {
        for (final entry in await folder.list()) {
          if (p.extension(entry.fileName).toLowerCase() == '.mbtiles' &&
              !await folder.containsFile('${entry.fileName}${WorkspaceOrthophotoImport.markerSuffix}')) {
            files['$prefix${entry.fileName}'] = entry;
          }
        }
      } catch (_) {
        // The other folder remains available if this storage is offline.
      }
    }

    if (!StoragePaths.workspaceActive) await readFolder(_orthophotoFolder, orthophotoPrefix);
    try {
      var folder = _sharedOrthophotoFolder;
      if (folder == null && !StoragePaths.workspaceActive) {
        final root = await LandmarkDocuments.sharedMediaDirectory();
        if (root != null) {
          folder = MediaFileFolderService(
            subfolder: kSharedOrthophotoSubfolder,
            baseDirectoryPath: p.join(root, kSharedOrthophotoSubfolder),
          );
        }
      }
      if (folder != null) await readFolder(folder, '${orthophotoPrefix}shared:');
    } catch (_) {}
    try {
      var folder = _workspaceOrthophotoFolder;
      if (folder == null && Platform.isAndroid) {
        final root = await const WorkspaceMediaRoot().resolve();
        folder = MediaFileFolderService(
          subfolder: kSharedOrthophotoSubfolder,
          baseDirectoryPath: p.join(root, kSharedOrthophotoSubfolder),
        );
      }
      if (folder != null) await readFolder(folder, '${orthophotoPrefix}workspace:');
    } catch (_) {}
    return files;
  }

  /// Runs in the background; copying itself verifies the SQLite database.
  Future<bool> normalizeManualOrthophotos() async {
    final normalize = _normalizeWorkspaceOrthophotos;
    if (normalize != null) return (await normalize()).isNotEmpty;
    if (!Platform.isAndroid) return false;
    return (await WorkspaceOrthophotoImport().normalizeManual()).isNotEmpty;
  }

  /// Every orthophoto MBTiles is a territory.
  ///
  /// Nameless: orthophotos aren't picked one by one, [MapState.orthophotosOn]
  /// shows them all at once (wherever the map happens to be), so the file
  /// name — often a real place name — never needs to appear in the UI.
  Future<List<MapSource>> _orthophotoSources() async {
    return [
      for (final entry in (await orthophotoFiles()).entries)
        MapSource(
          id: entry.key,
          name: '',
          tileUrlTemplate: 'mbtiles://${entry.value.path}',
          format: TileFormat.raster,
          storageMode: StorageMode.offlineRegion,
          canBeOverlay: true,
        ),
    ];
  }

  Future<List<MapSource>> _localSources() async {
    final installed = <MapSource>[];
    for (final dir in await _mapDirectories()) {
      if (dir.basename.startsWith(MapFileTransfer.stagingPrefix)) continue;
      if (_isImportDirectory(dir)) {
        installed.addAll((await _installedFiles(dir)).map((file) => file.source));
      } else if (await _regionSource(dir) case final source?) {
        installed.add(source);
      }
    }
    return [
      ...installed,
      for (final entry in await _mapsFolder.list())
        if (entry.fileName.toLowerCase().endsWith('.json'))
          MapSource(
            id: 'local-${entry.fileName}',
            name: entry.fileName.substring(0, entry.fileName.length - '.json'.length),
            // The style JSON itself: MapLibre's setStyle takes a URL or JSON.
            styleUrl: await _fileSystem.file(entry.path).readAsString(),
            format: TileFormat.vector,
            storageMode: StorageMode.offlineRegion,
          )
        else if (entry.fileName.toLowerCase().endsWith('.mbtiles'))
          MapSource(
            id: 'local-${entry.fileName}',
            name: entry.fileName.substring(0, entry.fileName.length - '.mbtiles'.length),
            // Raster until the file's metadata is read (a later block);
            // MapLibre opens .mbtiles through the mbtiles:// scheme.
            tileUrlTemplate: 'mbtiles://${entry.path}',
            format: TileFormat.raster,
            storageMode: StorageMode.offlineRegion,
            canBeOverlay: true,
          ),
    ];
  }
}

final catalogRepositoryProvider =
    Provider<CatalogRepository>((ref) => CatalogRepository(catalogUrl: Uri.parse(AppConfig.mapsCatalogUrl)));

/// The current catalog; [refresh] pulls a newer one from a URL.
class CatalogNotifier extends AsyncNotifier<List<MapProvider>> {
  bool _normalizing = false;
  @override
  Future<List<MapProvider>> build() async {
    final repository = ref.read(catalogRepositoryProvider);
    final providers = await repository.load();
    final url = repository.catalogUrl;
    unawaited(_normalizeQuietly());
    if (url != null) unawaited(_refreshQuietly(url));
    return providers;
  }

  /// The server's catalog at start-up. Without a connection the built-in
  /// catalog simply stays.
  Future<void> _refreshQuietly(Uri url) async {
    try {
      await refresh(url);
    } catch (_) {}
  }

  Future<void> refresh(Uri url) async {
    final repository = ref.read(catalogRepositoryProvider);
    await repository.refreshFromUrl(url);
    state = AsyncData(await repository.load());
  }

  Future<void> _normalizeQuietly() async {
    if (_normalizing) return;
    _normalizing = true;
    try {
      final repository = ref.read(catalogRepositoryProvider);
      if (await repository.normalizeManualOrthophotos() && ref.mounted) {
        final providers = await repository.load();
        if (ref.mounted) state = AsyncData(providers);
      }
    } catch (_) {
      // A bad or incomplete file must not prevent the rest of the catalog loading.
    } finally {
      _normalizing = false;
    }
  }

  /// Re-reads local files, e.g. after a .mbtiles import.
  Future<void> reload() async {
    state = AsyncData(await ref.read(catalogRepositoryProvider).load());
    unawaited(_normalizeQuietly());
  }
}

final catalogProvider = AsyncNotifierProvider<CatalogNotifier, List<MapProvider>>(CatalogNotifier.new);

/// [CatalogRepository.localMapInfo], re-read whenever the catalog changes
/// (a region installed or deleted). Empty when the folder can't be read.
final localMapInfoProvider = FutureProvider<Map<String, LocalMapInfo>>((ref) async {
  await ref.watch(catalogProvider.future);
  try {
    return await ref.read(catalogRepositoryProvider).localMapInfo();
  } catch (_) {
    return const {};
  }
});
