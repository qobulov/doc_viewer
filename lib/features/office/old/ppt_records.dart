import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../styled_text.dart';
import 'compound_file.dart';

/// A piece of a PPT file; containers have others inside.
class PptRecord {
  const PptRecord(this.type, this.instance, this.data);

  final int type;
  final int instance;
  final Uint8List data;

  static Iterable<PptRecord> all(Uint8List bytes) sync* {
    var at = 0;
    while (at + 8 <= bytes.length) {
      final length = bytes.u32(at + 4);
      if (at + 8 + length > bytes.length) return;
      yield PptRecord(
        bytes.u16(at + 2),
        bytes.u16(at) >> 4,
        bytes.part(at + 8, length),
      );
      at += 8 + length;
    }
  }

  static PptRecord? at(Uint8List bytes, int place) =>
      place + 8 > bytes.length ||
          place + 8 + bytes.u32(place + 4) > bytes.length
      ? null
      : all(bytes.part(place, 8 + bytes.u32(place + 4))).firstOrNull;

  Iterable<PptRecord> get children => all(data);

  PptRecord? child(int type, {int? instance}) {
    for (final record in children) {
      if (record.type == type &&
          (instance == null || record.instance == instance)) {
        return record;
      }
    }
    return null;
  }
}

/// The settings of a paragraph; null means "as in the master".
class PptParagraph {
  const PptParagraph({this.hasBullet, this.bullet, this.align, this.indent});

  final bool? hasBullet;
  final int? bullet;
  final int? align;

  /// In master units, 576 to the inch.
  final int? indent;

  PptParagraph under(PptParagraph top) => PptParagraph(
    hasBullet: top.hasBullet ?? hasBullet,
    bullet: top.bullet ?? bullet,
    align: top.align ?? align,
    indent: top.indent ?? indent,
  );
}

typedef PptLevel = ({PptParagraph paragraph, RunLook look});

/// Reads the settings of texts one after another.
class PptStyleReader {
  PptStyleReader(this._data, this._colors);

  final Uint8List _data;
  final List<Color> _colors;
  int at = 0;

  bool get isAtEnd => at + 4 > _data.length;

  int u16() => _data.u16((at += 2) - 2);
  int u32() => _data.u32((at += 4) - 4);

  /// In the order of the file, not of the bits.
  PptParagraph paragraph() {
    final mask = u32();
    int? field(int bit) => mask >> bit & 1 == 0 ? null : u16();
    final flags = mask & 0xF == 0 ? null : u16();
    final bullet = field(7);
    field(4);
    field(6);
    if (mask >> 5 & 1 == 1) u32();
    final align = field(11);
    field(12);
    field(13);
    field(14);
    final indent = field(8);
    field(10);
    field(15);
    if (mask >> 20 & 1 == 1) {
      final tabs = u16();
      at += 4 * tabs;
    }
    field(16);
    if (mask & 0xE0000 != 0) u16();
    field(21);
    return PptParagraph(
      hasBullet: mask & 1 == 0 ? null : flags! & 1 == 1,
      bullet: bullet,
      align: align,
      indent: indent,
    );
  }

  RunLook look() {
    final mask = u32();
    final flags = mask & 0xFFFF == 0 ? 0 : u16();
    bool? flag(int bit) => mask >> bit & 1 == 0 ? null : flags >> bit & 1 == 1;
    for (final bit in const [16, 21, 22, 23]) {
      if (mask >> bit & 1 == 1) u16();
    }
    final size = mask >> 17 & 1 == 0 ? null : u16().toDouble();
    final color = mask >> 18 & 1 == 0 ? null : pptColor(u32(), _colors);
    if (mask >> 19 & 1 == 1) u16();
    return RunLook(
      bold: flag(0),
      italic: flag(1),
      underline: flag(2),
      size: size,
      color: color,
    );
  }

  /// The settings of a text in the master, one for each level.
  List<PptLevel> levels(int type) => [
    for (var i = u16(); i > 0; i--)
      () {
        if (type >= 5) u16();
        return (paragraph: paragraph(), look: look());
      }(),
  ];
}

/// In texts the last byte tells whether the color is one of the scheme.
Color? pptColor(int value, List<Color> scheme) {
  final index = value >> 24;
  if (index < 8) return scheme.elementAtOrNull(index);
  return index == 0xFE ? _rgb(value) : null;
}

/// In drawings the scheme is marked in another way.
Color? drawingColor(int value, List<Color> scheme) => switch (value >> 24) {
  0 || 2 => _rgb(value),
  8 => scheme.elementAtOrNull(value & 0xFF),
  _ => null,
};

Color _rgb(int value) =>
    Color.fromARGB(255, value & 255, value >> 8 & 255, value >> 16 & 255);
