import 'package:app/explorer/ldk/ldk_editor.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';
import '../landmark_test_helpers.dart';

void main() {
  test('editing an LDK saves entries in the destination folder and preserves visibility on deletion', () async {
    final fixture = await ServicesFixture.create();
    addTearDown(() => fixture.root.delete(recursive: true));
    final services = fixture.services;
    final path = await services.repository.save(LandmarkFile.of(const LdkFileObject()));
    Future<LdkEditor> current() async =>
        LdkEditor(services, path, (await services.repository.load(path)).content as LdkFileObject);

    await (await current()).appendFolder([], 'First');
    await (await current()).appendFolder([], 'Second');
    await (await current()).appendObject([0], wpt('Bench', 1, 1));
    await (await current()).appendObject([1], wpt('Tree', 2, 2));
    await (await current()).move([0], [1]);
    var file = (await current()).file;
    final root = ldkRoot(file);
    expect((ldkEntry(root, [0]) as LandmarkTreeFolder).name, 'Second');
    expect((ldkEntry(root, [0, 1]) as LandmarkTreeFolder).name, 'First');
    expect((ldkEntry(root, [0, 1, 0]) as LandmarkTreeItem).index, 0);

    services.onScreen.hide(LandmarkItem.nestedPath(path, 1));
    await (await current()).delete([0, 1]);
    file = (await current()).file;
    expect(file.objects.single.userMetadata.name, 'Tree');
    expect((ldkEntry(ldkRoot(file), [0, 0]) as LandmarkTreeItem).index, 0);
    expect(services.onScreen.isVisible(LandmarkItem.nestedPath(path, 0)), isFalse);

    await (await current()).appendObject([0], wpt('Rock', 3, 3));
    expect(services.onScreen.isVisible(LandmarkItem.nestedPath(path, 1)), isTrue);
  });
}
