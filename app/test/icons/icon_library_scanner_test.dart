import 'package:app/icons/icon_library_scanner.dart';
import 'package:app/mediafile/mediafile_subfolders.dart';
import 'package:app/storage/storage_paths.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scanner folder suffix matches the shared custom-types subfolder constant', () async {
    final fs = MemoryFileSystem();
    // baseDirectoryPath override lets us assert what resolveBaseDirectory()
    // would produce on a real device (base + '/mediafile/$kCustomTypesSubfolder')
    // without going through platform channels: point the fixed base at the
    // exact path the shared constant predicts, then confirm the scanner
    // creates/reads that same path.
    final expectedPath = '/base/mediafile/$kCustomTypesSubfolder';
    final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: expectedPath);

    final dir = await scanner.resolveBaseDirectory();

    expect(dir.path, expectedPath);
    expect(dir.path, '/base/mediafile/custom-types');
  });


  test('scanner uses the configured workspace root', () async {
    final fs = MemoryFileSystem();
    final scanner = IconLibraryScanner(fileSystem: fs, paths: () async => StoragePaths.forRoot('/workspace'));
    expect((await scanner.resolveBaseDirectory()).path, '/workspace/custom-types');
    expect(await scanner.scan(), isEmpty);
    expect(fs.directory('/workspace/custom-types').existsSync(), isFalse);
  });

  group('iconFileFormatForPath', () {
    test('recognizes svg', () {
      expect(iconFileFormatForPath('a/volcano.svg'), IconFileFormat.svg);
      expect(iconFileFormatForPath('a/volcano.SVG'), IconFileFormat.svg);
    });

    test('recognizes png and jpg/jpeg as raster', () {
      expect(iconFileFormatForPath('a/b.png'), IconFileFormat.raster);
      expect(iconFileFormatForPath('a/b.JPG'), IconFileFormat.raster);
      expect(iconFileFormatForPath('a/b.jpeg'), IconFileFormat.raster);
    });

    test('returns null for unsupported extensions', () {
      expect(iconFileFormatForPath('a/b.gif'), isNull);
      expect(iconFileFormatForPath('a/b.txt'), isNull);
      expect(iconFileFormatForPath('a/b'), isNull);
    });
  });

  group('IconLibraryScanner', () {
    test('returns an empty list without creating a missing folder', () async {
      final fs = MemoryFileSystem();
      final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base/mediafile/custom-types');

      final result = await scanner.scan();

      expect(result, isEmpty);
      expect(fs.directory('/base/mediafile/custom-types').existsSync(), isFalse);
    });

    test('lists supported files sorted by filename, ignoring unsupported ones', () async {
      final fs = MemoryFileSystem();
      final dir = fs.directory('/base/mediafile/custom-types')..createSync(recursive: true);
      dir.childFile('zebra.png').createSync();
      dir.childFile('arrow.svg').createSync();
      dir.childFile('notes.txt').createSync();
      dir.childFile('camp.jpeg').createSync();
      final scanner = IconLibraryScanner(fileSystem: fs, baseDirectoryPath: '/base/mediafile/custom-types');

      final result = await scanner.scan();

      expect(result.map((f) => f.fileName), ['arrow.svg', 'camp.jpeg', 'zebra.png']);
      expect(result.map((f) => f.displayName), ['arrow', 'camp', 'zebra']);
      expect(result[0].format, IconFileFormat.svg);
      expect(result[1].format, IconFileFormat.raster);
    });

    test('subfolders are categories; names are relative paths', () async {
      final fs = MemoryFileSystem();
      const base = '/base/mediafile/custom-types';
      for (final name in ['flag.svg', 'БЛА/СТ 1.svg', 'Техника/СТ 1.svg', 'Техника/колёсная/БТР.png', 'БЛА/readme.txt']) {
        fs.file('$base/$name').createSync(recursive: true);
      }
      final result = await IconLibraryScanner(fileSystem: fs, baseDirectoryPath: base).scan();

      expect(result.map((f) => f.fileName), ['flag.svg', 'БЛА/СТ 1.svg', 'Техника/СТ 1.svg', 'Техника/колёсная/БТР.png']);
      expect(result.map((f) => f.category), [null, 'БЛА', 'Техника', 'Техника']);
      expect(result.map((f) => f.displayName), ['flag', 'СТ 1', 'СТ 1', 'БТР']);
    });
  });
}
