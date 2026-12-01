import 'package:app/explorer/item_row.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('area rows show selected area units even when a perimeter exists', () {
    final item = LandmarkItem(
      path: 'field.area', name: 'Поле', type: LandmarkType.area,
      createdAt: 0, updatedAt: 0, fileSizeBytes: 0, fileModifiedAt: DateTime(2020),
      lengthMeters: 100, areaSquareMeters: 10000,
    );
    expect(ItemRow.subtitleFor(item), contains('10000 м²'));
    expect(ItemRow.subtitleFor(item, units: const UnitSettings(area: AreaUnit.metricHectares)), contains('1,00 га'));
  });
}
