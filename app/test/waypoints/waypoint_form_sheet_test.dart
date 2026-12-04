import 'package:app/icons/icon_library_scanner.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/waypoints/waypoint_color.dart';
import 'package:app/waypoints/waypoint_form_sheet.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LandmarkItem _existingWaypoint({String kind = 'water', String? description = 'Old note'}) => LandmarkItem(
  path: '/m/w1.wpt',
  name: 'Old name',
  type: LandmarkType.waypoint,
  kind: kind,
  description: description,
  latitude: 1.0,
  longitude: 2.0,
  createdAt: 0,
  updatedAt: 0,
  fileSizeBytes: 0,
  fileModifiedAt: DateTime.utc(2026, 8, 22),
);

Widget _harness(
  VoidCallback onOpen,
  ValueChanged<WaypointFormResult?> onResult, {
  LandmarkItem? existing,
  IconLibraryScanner? iconScanner,
  int markerColorArgb = DisplaySettings.defaultMarkerColorArgb,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            onOpen();
            final result = await showWaypointFormSheet(
              context,
              existing: existing,
              iconScanner: iconScanner,
              markerColorArgb: markerColorArgb,
            );
            onResult(result);
          },
          child: const Text('Open'),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('save is disabled until a name is entered, then submits name/type/note', (tester) async {
    WaypointFormResult? result;
    await tester.pumpWidget(_harness(() {}, (r) => result = r));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final saveButton = tester.widget<FilledButton>(find.byKey(const Key('waypoint_save_button')));
    expect(saveButton.onPressed, isNull);

    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Summit');
    await tester.pump();
    await tester.tap(find.byKey(const Key('waypoint_type_chip_water')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('waypoint_note_field')), 'Bring rope');
    await tester.pump();

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.name, 'Summit');
    expect(result!.type, 'water');
    expect(result!.note, 'Bring rope');
  });

  testWidgets('pre-fills fields when editing an existing waypoint', (tester) async {
    await tester.pumpWidget(_harness(() {}, (_) {}, existing: _existingWaypoint()));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Old name'), findsOneWidget);
    expect(find.text('Old note'), findsOneWidget);
    final waterChip = tester.widget<ChoiceChip>(find.byKey(const Key('waypoint_type_chip_water')));
    expect(waterChip.selected, isTrue);
  });

  testWidgets('returns null when dismissed without saving', (tester) async {
    WaypointFormResult? result =
        const WaypointFormResult(name: 'sentinel', type: 'generic', note: '', color: null, iconFileName: null);
    await tester.pumpWidget(_harness(() {}, (r) => result = r));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });

  testWidgets('a generic waypoint previews the configured placemark color', (tester) async {
    const configured = 0x8031AB38;
    await tester.pumpWidget(_harness(() {}, (_) {}, markerColorArgb: configured));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final swatch = tester.widget<Container>(find.byKey(const Key('waypoint_color_swatch')));
    final decoration = swatch.decoration as BoxDecoration;
    expect(decoration.color, const Color(configured));
  });

  testWidgets('falls back to the configured placemark color for an unrecognized type', (tester) async {
    final existing = _existingWaypoint(kind: 'not-a-real-type', description: null);
    await tester.pumpWidget(_harness(() {}, (_) {}, existing: existing));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final swatch = tester.widget<Container>(find.byKey(const Key('waypoint_color_swatch')));
    final decoration = swatch.decoration as BoxDecoration;
    expect(decoration.color, const Color(DisplaySettings.defaultMarkerColorArgb));
  });

  testWidgets('picking a color in the dialog carries it into the form result', (tester) async {
    WaypointFormResult? result;
    await tester.pumpWidget(_harness(() {}, (r) => result = r));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Summit');
    await tester.pump();

    await tester.tap(find.byKey(const Key('waypoint_color_swatch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waypoint_color_picker_select_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    // Confirming without edits saves the color initially shown by the picker.
    expect(result!.color, colorToHex(const Color(DisplaySettings.defaultMarkerColorArgb)));
  });

  testWidgets('reset to default clears a previously-picked color', (tester) async {
    WaypointFormResult? result;
    await tester.pumpWidget(_harness(() {}, (r) => result = r, existing: _existingWaypoint()));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_color_swatch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waypoint_color_picker_select_button')));
    await tester.pumpAndSettle();

    // Now open again and reset.
    await tester.tap(find.byKey(const Key('waypoint_color_swatch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waypoint_color_picker_reset_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    expect(result!.color, isNull);
  });

  testWidgets('changing type does not clear a previously-picked custom color', (tester) async {
    WaypointFormResult? result;
    await tester.pumpWidget(_harness(() {}, (r) => result = r));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Summit');
    await tester.pump();

    await tester.tap(find.byKey(const Key('waypoint_color_swatch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waypoint_color_picker_select_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_type_chip_water')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    expect(result!.type, 'water');
    expect(result!.color, colorToHex(const Color(DisplaySettings.defaultMarkerColorArgb)));
  });

  testWidgets('picking a raster icon hides the color swatch', (tester) async {
    final fs = MemoryFileSystem();
    final dir = fs.directory('/base')..createSync(recursive: true);
    dir.childFile('camp.png').createSync();
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base');

    await tester.pumpWidget(_harness(() {}, (_) {}, iconScanner: scanner));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('waypoint_color_swatch')), findsOneWidget);

    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_tile_camp.png')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('waypoint_color_swatch')), findsNothing);
  });

  testWidgets('picking an svg icon keeps the color swatch visible', (tester) async {
    final fs = MemoryFileSystem();
    final dir = fs.directory('/base')..createSync(recursive: true);
    dir.childFile('marker.svg').createSync();
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base');

    await tester.pumpWidget(_harness(() {}, (_) {}, iconScanner: scanner));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_tile_marker.svg')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('waypoint_color_swatch')), findsOneWidget);
  });

  testWidgets('picking "Стандартная" after a raster pick brings the color swatch back and clears iconFileName', (tester) async {
    final fs = MemoryFileSystem();
    final dir = fs.directory('/base')..createSync(recursive: true);
    dir.childFile('camp.png').createSync();
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base');
    WaypointFormResult? result;

    await tester.pumpWidget(_harness(() {}, (r) => result = r, iconScanner: scanner));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Summit');
    await tester.pump();

    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_tile_camp.png')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_default_tile')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('waypoint_color_swatch')), findsOneWidget);

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    expect(result!.iconFileName, isNull);
  });

  testWidgets('submitted result carries the picked icon file name', (tester) async {
    final fs = MemoryFileSystem();
    final dir = fs.directory('/base')..createSync(recursive: true);
    dir.childFile('marker.svg').createSync();
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base');
    WaypointFormResult? result;

    await tester.pumpWidget(_harness(() {}, (r) => result = r, iconScanner: scanner));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('waypoint_name_field')), 'Summit');
    await tester.pump();
    await tester.tap(find.byKey(const Key('waypoint_icon_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('icon_picker_tile_marker.svg')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();

    expect(result!.iconFileName, 'marker.svg');
  });

  testWidgets('does not overflow when keyboard viewInsets reduce available height', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 720),
          viewInsets: EdgeInsets.only(bottom: 350),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: WaypointFormSheet(existing: _existingWaypoint()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('waypoint_save_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('waypoint_save_button')), findsOneWidget);
  });
}
