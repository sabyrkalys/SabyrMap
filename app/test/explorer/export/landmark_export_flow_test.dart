import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/explorer/export/landmark_export_flow.dart';
import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/export/export_options_schema.dart';
import 'package:app/landmarks/import_export/export/export_result.dart';
import 'package:app/landmarks/import_export/registry/export_adapter.dart';
import 'package:app/landmarks/import_export/registry/format_capability.dart';
import 'package:app/landmarks/import_export/registry/format_descriptor.dart';
import 'package:app/landmarks/import_export/registry/import_adapter.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../landmarks/services/fixture.dart';
import '../landmark_test_helpers.dart';

/// Простой текстовый формат без параметров: имена объектов по строкам.
class _NamesAdapter extends ExportAdapter {
  const _NamesAdapter();

  @override
  String get formatId => 'names';

  @override
  ExportOptionsSchema get optionsSchema => const ExportOptionsSchema();

  @override
  Future<Uint8List> serialize(List<LandmarkObject> objects, ExportOptions options, {WarningSink? onWarning}) async =>
      utf8.encode(objects.map((o) => o.userMetadata.name).join('\n'));

  @override
  String extensionFor(ExportOptions options) => 'txt';
}

void main() {
  late ServicesFixture f;
  late String path;
  ExportResult? result;
  var finished = false;

  /// Запускает поток для файла, созданного [make].
  Future<void> start(WidgetTester tester, Future<String> Function() make) async {
    result = null;
    finished = false;
    await tester.runAsync(() async {
      f = await ServicesFixture.create();
      path = await make();
    });
    await tester.pumpWidget(
      hostApp(f.services, (context) async {
        result = await LandmarkExportFlow.start(context, path);
        finished = true;
      }),
    );
    await tester.tap(find.byKey(const Key('host_button')));
  }

  Future<void> dispose(WidgetTester tester) => tester.runAsync(() async => f.root.deleteSync(recursive: true));

  testWidgets('mixed container shows the external formats and photo options', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await start(
      tester,
      () => f.services.repository.save(
        LandmarkFile.of(
          LdkFileObject(
            userMetadata: named('Поход'),
            objects: [
              wpt('Перевал', 42.8, 74.5),
              TrackObject(
                segments: [
                  TrackSegment(locations: [loc(42.8, 74.5), loc(42.9, 74.6)]),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('ldk_export_formats')));
    expect(find.text('Экспортировать как'), findsOneWidget);
    for (final format in ['gpx', 'kml', 'kmz', 'dxf']) {
      expect(find.byKey(Key('ldk_export_format_$format')).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('ldk_export_options_button')));
    await tester.pumpAndSettle();
    expect(find.text('Размер фотографий в KMZ'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ldk_export_cancel')));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(result, isNull);
    await dispose(tester);
  });

  testWidgets('a file with no exportable objects shows a message', (tester) async {
    await start(tester, () => createLdk(f.services, 'Поход'));
    await pumpUntil(tester, find.text(LandmarkExportFlow.unsupported));
    expect(find.byKey(const Key('ldk_export_formats')), findsNothing);
    expect(result, isNull);
    await dispose(tester);
  });

  testWidgets('GPX writes directly to the exports directory with open and share actions', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 1024);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await start(tester, () => createWaypoint(f.services, 'Перевал', f.paths.importDefault));
    await pumpUntil(tester, find.byKey(const Key('ldk_export_format_gpx')));
    await tester.tap(find.byKey(const Key('ldk_export_format_gpx')));
    await pumpUntil(tester, find.byKey(const Key('ldk_export_result')));

    for (final key in ['ldk_export_send_apex', 'ldk_export_share', 'ldk_export_open', 'ldk_export_ok']) {
      expect(find.byKey(Key(key)).hitTestable(), findsOneWidget);
    }
    final shown = tester.widget<SelectableText>(find.byType(SelectableText));
    await tester.tap(find.byKey(const Key('ldk_export_ok')));
    await tester.pumpAndSettle();
    expect(result!.success, isTrue);
    expect(shown.data, result!.filePath);
    expect(result!.filePath, p.join(f.paths.exportedLandmarks, 'Pereval.gpx'));
    expect(File(result!.filePath!).readAsStringSync(), contains('Перевал'));
    await dispose(tester);
  });

  testWidgets('registered exporters can save without format-specific UI', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 1024);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await start(tester, () async {
      f.services.formatRegistry.register(
        FormatDescriptor(
          id: 'names',
          displayName: 'Имена',
          extensions: const ['txt'],
          capabilities: const {FormatCapability.exportWaypoint},
          exportAdapter: const _NamesAdapter(),
        ),
      );
      return createWaypoint(f.services, 'Перевал', f.paths.landmarks);
    });
    final row = find.byKey(const Key('ldk_export_format_names'));
    await pumpUntil(tester, row);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(row.hitTestable(), findsOneWidget);
    await tester.tap(row);
    await pumpUntil(tester, find.byKey(const Key('ldk_export_result')));
    expect(find.byKey(const Key('ldk_export_send_apex')), findsNothing);
    await tester.tap(find.byKey(const Key('ldk_export_ok')));
    await tester.pumpAndSettle();
    expect(File(result!.filePath!).readAsStringSync(), 'Перевал');
    await dispose(tester);
  });
}
