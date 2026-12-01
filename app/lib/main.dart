import 'dart:io';

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show MapLibreMap;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/landmark_services_provider.dart';
import 'explorer/local_landmarks_screen.dart';
import 'icons/icon_metadata_migration.dart';
import 'icons/waypoint_icon_store.dart';
import 'home/home_shell.dart';
import 'l10n/app_localizations.dart';
import 'settings/settings_service.dart';
import 'landmarks/services/landmark_services.dart';
import 'licenses.dart';
import 'mediafile/seed_files.dart';
import 'map/transfer/workspace_orthophoto_import.dart';
import 'net/trusted_certificates.dart';
import 'share/landmark_documents.dart';
import 'storage/storage_paths.dart';
import 'storage/workspace_cutover.dart';
import 'system_ui.dart';
import 'theme/app_theme.dart';
import 'theme/app_text_scaler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Карта на Android — гибридной композицией, а не виртуальным дисплеем:
  // виртуальный дисплей после поворота экрана замирал (картинка карты
  // переставала обновляться до перезапуска приложения).
  MapLibreMap.useHybridComposition = true;
  await configureSystemUi();
  await installTrustedCertificates();
  registerThirdPartyLicenses();
  await WorkspaceCutover.activateOnAndroid();
  await installSeedFiles(workspace: StoragePaths.workspaceActive);
  if (Platform.isAndroid) {
    try {
      await WorkspaceOrthophotoImport().recoverCompleted();
    } on Exception catch (error) {
      debugPrint('Не удалось проверить прерванные импорты карт: $error');
    }
  }
  final services = await LandmarkServices.bootstrap(shareService: const LandmarkDocuments());
  // Значки из библиотеки — из защищённого хранилища в файлы точек (один раз).
  await IconMetadataMigration.run(services, SecureWaypointIconStore());
  runApp(
    ProviderScope(
      overrides: [
        landmarkServicesProvider.overrideWithValue(services),
        onScreenRegistryProvider.overrideWithValue(services.onScreen),
        allMarkersOpenerProvider.overrideWithValue(
          (context) =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LocalLandmarksScreen())),
        ),
        markerGroupFoldersProvider.overrideWithValue(
          MarkerGroupFolders(
            unsorted: await services.folders.getDefaultFolder(),
            myMarkers: services.repository.storage.paths.landmarks,
            appRoot: services.repository.storage.paths.appRoot,
          ),
        ),
      ],
      child: const SabyrMapApp(),
    ),
  );
}

class SabyrMapApp extends ConsumerWidget {
  const SabyrMapApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsServiceProvider);
    return ListenableBuilder(
      listenable: settings.nightMode,
      builder: (context, _) => MaterialApp(
        title: 'SabyrMap',
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(textScaler: AppTextScaler(media.textScaler)),
            child: child!,
          );
        },
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: settings.nightMode.value ? ThemeMode.dark : ThemeMode.light,
        home: const HomeShell(),
      ),
    );
  }
}
