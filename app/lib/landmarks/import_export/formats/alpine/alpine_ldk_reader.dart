import 'dart:convert';
import 'dart:typed_data';

import '../../../models/landmark_file.dart';
import '../../../models/landmark_hierarchy.dart';
import '../../../serialization/binary_reader.dart';
import '../../../serialization/location_codec.dart';

/// Reads the documented, single-block LDK node layout. Rejects unsupported
/// structures rather than importing a silently incomplete collection.
class AlpineLdkReader {
  AlpineLdkReader(this.bytes);

  static const pictureReferenceKey = 'alpine_picture_reference';
  static const iconReferenceKey = 'alpine_icon_reference';

  final Uint8List bytes;
  final objects = <LandmarkObject>[];
  final warnings = <String>[];
  final pictures = <int, String>{};
  final icons = <int, String>{};
  final _visited = <int>{};

  BinaryReader _at(int offset) {
    if (offset < 0 || offset >= bytes.length) throw const FormatException('Повреждено смещение в LDK');
    return BinaryReader(Uint8List.sublistView(bytes, offset));
  }

  LandmarkTreeFolder read() {
    final reader = _at(0);
    if (reader.readInt() != 0x4c444b3a || reader.readInt() != 1) {
      throw const FormatException('Неподдерживаемая версия LDK AlpineQuest');
    }
    return _node(reader.readLong(), 0);
  }

  LandmarkTreeFolder _node(int offset, int depth) {
    if (depth > 64 || !_visited.add(offset)) throw const FormatException('Повреждена структура папок LDK');
    final reader = _at(offset);
    if (reader.readInt() != 0x00015555) throw const FormatException('Повреждён узел LDK');
    reader.readInt();
    final metadataOffset = reader.readLong();
    reader.readLong();
    final metadataReader = _at(metadataOffset + 32);
    final metadata = _metadata(metadataReader, 1);
    final type = reader.readInt();
    final int total;
    final int folders;
    final int files;
    if (type == 0x00025555) {
      total = reader.readInt();
      folders = reader.readInt();
      files = reader.readInt();
      if (reader.readLong() != 0) throw const FormatException('Многостраничный список LDK пока не поддерживается');
    } else if (type == 0x00045555) {
      folders = reader.readInt();
      files = reader.readInt();
      total = folders + files;
    } else {
      throw const FormatException('Неизвестный список LDK');
    }
    if (folders < 0 || files < 0 || total < folders + files || total > 100000) {
      throw const FormatException('Неверное количество элементов LDK');
    }
    final children = <LandmarkTreeEntry>[];
    final folderOffsets = <int>[];
    for (var i = 0; i < folders; i++) {
      folderOffsets.add(reader.readLong());
      reader.readInt();
    }
    reader.skip((total - folders - files) * 12);
    final fileOffsets = <int>[];
    for (var i = 0; i < files; i++) {
      fileOffsets.add(reader.readLong());
      reader.readInt();
    }
    for (final child in folderOffsets) {
      children.add(_node(child, depth + 1));
    }
    for (final item in fileOffsets) {
      children.add(LandmarkTreeItem(objects.length));
      objects.add(readObject(_data(item)));
    }
    return LandmarkTreeFolder(
      name: metadata['name'] as String?,
      description: metadata['desc'] as String?,
      children: children,
    );
  }

  Uint8List _data(int offset) {
    final reader = _at(offset);
    if (reader.readInt() != 0x00105555) throw const FormatException('Повреждён блок данных LDK');
    reader.readInt();
    final total = reader.readLong();
    final size = reader.readLong();
    final next = reader.readLong();
    if (total < 1 || total > size || next != 0 || size > reader.remaining) {
      throw const FormatException('Многочастный блок LDK пока не поддерживается');
    }
    return reader.readBytes(size);
  }

  LandmarkObject readObject(Uint8List data) {
    final reader = BinaryReader(data);
    final kind = reader.readByte();
    if (kind != 0x65 && kind != 0x68 && kind != 0x69) {
      throw const FormatException('Файл содержит тип метки AlpineQuest, который пока не поддерживается');
    }
    final header = reader.readInt();
    final expected = switch (kind) { 0x65 => 0x50500a, 0x68 => 0x50500e, _ => 0x50500d };
    if (header >> 8 != expected) throw const FormatException('Повреждён заголовок метки');
    final version = (header & 0xff) + 100;
    if (version != 101) {
      throw const FormatException('Неподдерживаемая версия точки AlpineQuest');
    }
    final headerSize = reader.readInt();
    if (kind == 0x65) {
      reader.skip(headerSize);
      final metadata = _metadata(reader, 3);
      return WaypointObject(location: LocationCodec.read(reader), userMetadata: _user(metadata));
    }
    _metadata(reader, 3); // Technical metadata precedes the user metadata.
    final user = _user(_metadata(reader, 3));
    if (kind == 0x69) {
      final count = _count(reader);
      if (count != 1 || reader.readInt() != -1) {
        throw const FormatException('Сложная область LDK пока не поддерживается');
      }
      final locations = _count(reader);
      final outline = [for (var i = 0; i < locations; i++) LocationCodec.read(reader)];
      if (reader.readInt() != 0) throw const FormatException('Область с вырезами пока не поддерживается');
      if (outline.length > 1 && outline.first == outline.last) outline.removeLast();
      return AreaObject(userMetadata: user, polygons: [AreaPolygon(outline: outline)]);
    }
    final waypointCount = _count(reader);
    final waypoints = <WaypointObject>[];
    for (var i = 0; i < waypointCount; i++) {
      final metadata = _metadata(reader, 3);
      waypoints.add(WaypointObject(location: LocationCodec.read(reader), userMetadata: _user(metadata, references: false)));
    }
    final segmentCount = _count(reader);
    final segments = <TrackSegment>[];
    for (var i = 0; i < segmentCount; i++) {
      final metadata = _metadata(reader, 3);
      final count = _count(reader);
      segments.add(TrackSegment(
        userMetadata: _user(metadata, references: false),
        locations: [for (var j = 0; j < count; j++) LocationCodec.read(reader)],
      ));
    }
    return TrackObject(userMetadata: user, waypoints: waypoints, segments: segments);
  }

  int _count(BinaryReader reader) {
    final count = reader.readInt();
    if (count < 0 || count > 100000) throw const FormatException('Неверное количество объектов LDK');
    return count;
  }

  LandmarkMetadata _user(Map<String, Object> data, {bool references = true}) {
    if (references) {
      if (data['picture'] case final String reference when reference.isNotEmpty) pictures[objects.length] = reference;
      if (data['icon'] case final String reference when reference.isNotEmpty) icons[objects.length] = reference;
    }
    return LandmarkMetadata(
      entries: {
        ...data.map((key, value) => MapEntry('alpine_$key', value)),
        if (data['picture'] case final String value) pictureReferenceKey: value,
        if (data['icon'] case final String value) iconReferenceKey: value,
        if (data['name'] case final String value) LandmarkMetadata.nameKey: value,
        if (data['desc'] case final String value) LandmarkMetadata.descriptionKey: value,
        if (data['comment'] case final String value) LandmarkMetadata.commentKey: value,
        if (data['icon'] case final String value) LandmarkMetadata.iconKey: value,
        if (data['color'] case final String value)
          if (int.tryParse(value.replaceFirst('#', ''), radix: 16) case final int color)
            LandmarkMetadata.colorKey: color,
      },
    );
  }

  Map<String, Object> _metadata(BinaryReader reader, int version) {
    final count = reader.readInt();
    if (count < -1 || count > 10000) throw const FormatException('Неверные метаданные LDK');
    final entries = <String, Object>{};
    for (var i = 0; i < count; i++) {
      final key = reader.readString();
      final type = reader.readInt();
      entries[key] = switch (type) {
        -1 => reader.readByte() != 0,
        -2 => reader.readLong(),
        -3 => reader.readDouble(),
        -4 => reader.readBytes(reader.readInt()),
        >= 0 => reader.readUtf8(type),
        _ => throw const FormatException('Неизвестный тип метаданных LDK'),
      };
    }
    if (version >= 3 && count >= 0) reader.readInt();
    if (version >= 2 && reader.readInt() > 0) {
      throw const FormatException('Расширенные метаданные LDK пока не поддерживаются');
    }
    return entries;
  }

  String encodedTree(LandmarkTreeFolder tree) => jsonEncode(tree.toJson());
}
