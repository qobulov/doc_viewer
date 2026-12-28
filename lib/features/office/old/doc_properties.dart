import 'dart:typed_data';
import 'dart:ui';

import '../styled_text.dart';
import 'compound_file.dart';

/// One change of the look: a code and its value.
typedef DocProperty = ({int code, Uint8List value});

/// The list of changes that DOC keeps for a run, a paragraph or a style.
Iterable<DocProperty> readProperties(Uint8List bytes) sync* {
  var at = 0;
  while (at + 2 <= bytes.length) {
    final code = bytes.u16(at);
    at += 2;
    final length = switch (code >> 13) {
      0 || 1 => 1,
      2 || 4 || 5 => 2,
      3 => 4,
      7 => 3,
      _ when at >= bytes.length => 0,
      // Table definitions have a length of two bytes, one too large.
      _ when code == DocCode.table =>
        at + 2 <= bytes.length ? bytes.u16(at) + 1 : 0,
      _ => bytes[at] + 1,
    };
    if (at + length > bytes.length) return;
    yield (code: code, value: bytes.part(at, length));
    at += length;
  }
}

/// The codes that the viewer understands.
abstract final class DocCode {
  static const deleted = 0x0800;
  static const bold = 0x0835;
  static const italic = 0x0836;
  static const strike = 0x0837;
  static const hidden = 0x083C;
  static const colorIndex = 0x2A42;
  static const underline = 0x2A3E;
  static const characterStyle = 0x4A30;
  static const size = 0x4A43;
  static const color = 0x6870;
  static const picture = 0x6A03;

  static const alignOld = 0x2403;
  static const align = 0x2461;
  static const inTable = 0x2416;
  static const rowEnd = 0x2417;
  static const listLevel = 0x260A;
  static const list = 0x460B;
  static const indentOld = 0x840F;
  static const indent = 0x845E;
  static const spaceAfter = 0xA414;
  static const depth = 0x6649;
  static const farProperties = 0x6646;
  static const table = 0xD608;
  static const tableFill = 0xD612;
}

const _colors = [
  null, 0xFF000000, 0xFF0000FF, 0xFF00FFFF, 0xFF00FF00, 0xFFFF00FF, //
  0xFFFF0000, 0xFFFFFF00, 0xFFFFFFFF, 0xFF00008B, 0xFF008B8B, 0xFF006400,
  0xFF8B008B, 0xFF8B0000, 0xFF808000, 0xFFA9A9A9, 0xFFC0C0C0,
];

/// Null for "automatic".
Color? docColor(Uint8List value, [int at = 0]) => value[at + 3] == 0xFF
    ? null
    : Color.fromARGB(255, value[at], value[at + 1], value[at + 2]);

/// The look of a run, with what the viewer must know about it.
class DocRun {
  const DocRun({
    this.look = const RunLook(),
    this.isHidden = false,
    this.picture,
  });

  final RunLook look;
  final bool isHidden;

  /// Where a picture is in the "Data" stream.
  final int? picture;

  DocRun changedBy(
    Uint8List properties, [
    RunLook Function(int style)? styleLook,
  ]) {
    final base = look;
    var result = look;
    var hidden = isHidden;
    var place = picture;
    for (final (:code, :value) in readProperties(properties)) {
      switch (code) {
        case DocCode.characterStyle:
          if (styleLook != null) {
            result = result.under(styleLook(value.u16(0)));
          }
        case DocCode.bold:
          result = result.under(RunLook(bold: _flag(value[0], base.bold)));
        case DocCode.italic:
          result = result.under(RunLook(italic: _flag(value[0], base.italic)));
        case DocCode.strike:
          result = result.under(RunLook(strike: _flag(value[0], base.strike)));
        case DocCode.underline:
          result = result.under(RunLook(underline: value[0] != 0));
        case DocCode.size:
          result = result.under(RunLook(size: value.u16(0) / 2));
        case DocCode.color:
          result = result.under(RunLook(color: docColor(value)));
        case DocCode.colorIndex:
          final color = _colors.elementAtOrNull(value[0]);
          if (color != null) {
            result = result.under(RunLook(color: Color(color)));
          }
        case DocCode.hidden || DocCode.deleted:
          hidden = _flag(value[0], hidden);
        case DocCode.picture:
          place = value.u32(0);
      }
    }
    return DocRun(look: result, isHidden: hidden, picture: place);
  }

  /// 0x80 is "as in the style" and 0x81 its opposite.
  static bool _flag(int value, bool? style) => switch (value) {
    0x80 => style ?? false,
    0x81 => !(style ?? false),
    _ => value != 0,
  };
}

/// The settings of a paragraph; also those of a table row, at its end.
class DocLayout {
  const DocLayout({
    this.align = TextAlign.start,
    this.indent,
    this.spaceAfter = 0,
    this.list = 0,
    this.level = 0,
    this.inTable = false,
    this.isRowEnd = false,
    this.depth = 1,
    this.row,
    this.fills = const [],
  });

  final TextAlign align;

  /// In twips.
  final int? indent;
  final int spaceAfter;

  /// The number of the list, 0 for none.
  final int list;
  final int level;
  final bool inTable;
  final bool isRowEnd;

  /// More than 1 inside a table in a table.
  final int depth;
  final List<DocColumn>? row;
  final List<Color?> fills;

  DocLayout changedBy(Uint8List properties) {
    var DocLayout(
      :align,
      :indent,
      :spaceAfter,
      :list,
      :level,
      :inTable,
      :isRowEnd,
      :depth,
      :row,
      :fills,
    ) = this;
    for (final (:code, :value) in readProperties(properties)) {
      switch (code) {
        case DocCode.align || DocCode.alignOld:
          align = switch (value[0]) {
            1 => TextAlign.center,
            2 => TextAlign.right,
            3 => TextAlign.justify,
            _ => TextAlign.start,
          };
        case DocCode.indent || DocCode.indentOld:
          indent = value.i16(0);
        case DocCode.spaceAfter:
          spaceAfter = value.u16(0);
        case DocCode.list:
          list = value.u16(0);
        case DocCode.listLevel:
          level = value[0].clamp(0, 8);
        case DocCode.inTable:
          inTable = value[0] != 0;
        case DocCode.rowEnd:
          isRowEnd = value[0] != 0;
        case DocCode.depth:
          depth = value.i32(0);
        case DocCode.table:
          row = _columns(value);
        case DocCode.tableFill:
          fills = [
            for (var at = 1; at + 10 <= value.length; at += 10)
              docColor(value, at + 4),
          ];
      }
    }
    return DocLayout(
      align: align,
      indent: indent,
      spaceAfter: spaceAfter,
      list: list,
      level: level,
      inTable: inTable,
      isRowEnd: isRowEnd,
      depth: depth,
      row: row,
      fills: fills,
    );
  }

  static List<DocColumn> _columns(Uint8List value) {
    final count = value[2];
    final cells = 3 + 2 * (count + 1);
    return [
      for (var i = 0; i < count; i++)
        (
          width: (value.i16(5 + 2 * i) - value.i16(3 + 2 * i)) / 20,
          // Joined with the cell on its left.
          isCovered:
              cells + 20 * i + 2 <= value.length &&
              value.u16(cells + 20 * i) & 2 != 0,
        ),
    ];
  }
}

/// The width is in points.
typedef DocColumn = ({double width, bool isCovered});
