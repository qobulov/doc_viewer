import 'dart:typed_data';

import '../docx_reader.dart' show DocImage;
import 'compound_file.dart';

typedef OfficeRecord = ({int type, Uint8List data});

/// The pieces of an Office drawing; containers have others inside.
Iterable<OfficeRecord> officeRecords(Uint8List bytes) sync* {
  var at = 0;
  while (at + 8 <= bytes.length) {
    final length = bytes.u32(at + 4);
    if (at + 8 + length > bytes.length) return;
    yield (type: bytes.u16(at + 2), data: bytes.part(at + 8, length));
    at += 8 + length;
  }
}

const _shape = 0xF004;
const _shapeId = 0xF00A;
const _shapeSettings = 0xF00B;
const storedPicture = 0xF007;

/// JPEG or PNG; others, such as WMF, cannot be shown.
Uint8List? officePicture(OfficeRecord record) {
  if (record.type < 0xF01A || record.type > 0xF117) return null;
  final data = record.data;
  // One or two checksums and a mark stand before the picture.
  for (final start in const [17, 33]) {
    if (start + 4 > data.length) return null;
    final sign = data.u32(start);
    if (sign == 0x474E5089 || sign & 0xFFFFFF == 0xFFD8FF) {
      return data.part(start, data.length - start);
    }
  }
  return null;
}

/// The picture that stands in the text at [place] of the "Data" stream. The
/// bytes are empty when its format is unknown.
DocImage? inlinePicture(Uint8List data, int place) {
  if (place + 68 > data.length) return null;
  final length = data.u32(place);
  final head = data.u16(place + 4);
  if (length < head || place + length > data.length) return null;
  var start = place + head;
  // The name of a linked file.
  if (data.u16(place + 6) == 0x66) start += 1 + data[start];
  Uint8List? bytes;
  for (final record in officeRecords(
    data.part(start, place + length - start),
  )) {
    bytes ??= record.type == storedPicture && record.data.length > 36
        ? officeRecords(
            record.data.part(
              36 + record.data[33],
              record.data.length - 36 - record.data[33],
            ),
          ).map(officePicture).nonNulls.firstOrNull
        : officePicture(record);
  }
  // Twips, and the scale in thousandths.
  double size(int at, int scale) =>
      data.u16(place + at) * data.u16(place + scale) / 20000;
  final width = size(28, 32), height = size(30, 34);
  if (width == 0 || height == 0) return null;
  return DocImage(bytes ?? Uint8List(0), width, height);
}

/// The pictures that float over the text, by the place of their anchor.
Map<int, List<DocImage>> floatingPictures({
  required Uint8List drawings,
  required Uint8List anchors,
  required Uint8List document,
}) {
  final result = <int, List<DocImage>>{};
  final pictureOf = _picturesOfShapes(drawings, document);
  final count = (anchors.length - 4) ~/ 30;
  for (var i = 0; i < count; i++) {
    final at = 4 * (count + 1) + 26 * i;
    final bytes = pictureOf[anchors.u32(at)];
    final width = (anchors.i32(at + 12) - anchors.i32(at + 4)) / 20;
    final height = (anchors.i32(at + 16) - anchors.i32(at + 8)) / 20;
    if (bytes == null || width <= 0 || height <= 0) continue;
    (result[anchors.u32(4 * i)] ??= []).add(DocImage(bytes, width, height));
  }
  return result;
}

Map<int, Uint8List> _picturesOfShapes(Uint8List drawings, Uint8List document) {
  if (drawings.length < 8) return const {};
  final stored = <Uint8List?>[];
  final numbers = <int, int>{};
  void visit(Uint8List bytes) {
    for (final record in officeRecords(bytes)) {
      switch (record.type) {
        case storedPicture:
          final place = record.data.length < 32 ? -1 : record.data.i32(28);
          stored.add(
            place < 0 || place >= document.length
                ? null
                : officeRecords(document.part(place, document.length - place))
                      .map(officePicture)
                      .firstOrNull,
          );
        case _shape:
          int? id, picture;
          for (final part in officeRecords(record.data)) {
            if (part.type == _shapeId) id = part.data.u32(0);
            if (part.type == _shapeSettings) picture ??= _pictureNumber(part);
          }
          if (id != null && picture != null) numbers[id] = picture;
        case >= 0xF000 && <= 0xF003:
          visit(record.data);
      }
    }
  }

  final common = 8 + drawings.u32(4);
  if (common > drawings.length) return const {};
  visit(drawings.part(0, common));
  // A byte before each drawing tells where it belongs.
  var at = common;
  while (at + 9 <= drawings.length) {
    final length = 8 + drawings.u32(at + 5);
    if (at + 1 + length > drawings.length) break;
    visit(drawings.part(at + 1, length));
    at += 1 + length;
  }
  return {
    for (final MapEntry(key: id, value: number) in numbers.entries)
      if (number > 0) id: ?stored.elementAtOrNull(number - 1),
  };
}

int? _pictureNumber(OfficeRecord settings) {
  for (var at = 0; at + 6 <= settings.data.length; at += 6) {
    if (settings.data.u16(at) & 0x3FFF == 0x104) {
      return settings.data.u32(at + 2);
    }
  }
  return null;
}
