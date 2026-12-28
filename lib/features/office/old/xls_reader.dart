import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../office_package.dart';
import '../xlsx/cell_format.dart';
import '../xlsx/workbook.dart';
import '../xlsx/xlsx_reader.dart';
import 'compound_file.dart';

/// Reads a workbook of Excel 97 to 2003 into what the viewer of XLSX shows.
Future<Workbook> readXls(String path) async {
  final workbook = await Isolate.run(() async {
    final bytes = await File(path).readAsBytes();
    return CompoundFile.isCompoundFile(bytes)
        ? XlsReader(CompoundFile(bytes)).read()
        : null;
  });
  // Many programs give the old name to a new file.
  return workbook ?? await readXlsx(path);
}

abstract final class _Type {
  static const formula = 0x06;
  static const end = 0x0A;
  static const startsIn1904 = 0x22;
  static const password = 0x2F;
  static const font = 0x31;
  static const more = 0x3C;
  static const column = 0x7D;
  static const sheet = 0x85;
  static const palette = 0x92;
  static const manyNumbers = 0xBD;
  static const manyBlanks = 0xBE;
  static const style = 0xE0;
  static const merged = 0xE5;
  static const texts = 0xFC;
  static const sharedText = 0xFD;
  static const blank = 0x201;
  static const number = 0x203;
  static const text = 0x204;
  static const boolOrError = 0x205;
  static const formulaText = 0x207;
  static const shortNumber = 0x27E;
  static const format = 0x41E;
  static const begin = 0x809;
}

typedef _Font = ({bool isBold, bool isItalic, int color});

class XlsReader {
  XlsReader(CompoundFile file) : _bytes = _workbook(file);

  static Uint8List _workbook(CompoundFile file) {
    final bytes = file.stream('Workbook');
    if (bytes == null || bytes.length < 8 || bytes.u16(4) != 0x600) {
      throw const DamagedOfficeFileException('Older than Excel 97');
    }
    return bytes;
  }

  final Uint8List _bytes;
  var _texts = const <String>[];
  final _fonts = <_Font>[];
  final _formats = <int, String>{};
  final _styles = <Uint8List>[];
  final _palette = [..._defaultPalette];

  /// The records of the part at [start], up to its end. A record that is too
  /// long goes on in others, which come with it.
  Iterable<({int type, List<Uint8List> parts})> _records(int start) sync* {
    var at = start;
    var depth = 0;
    while (at + 4 <= _bytes.length) {
      final type = _bytes.u16(at);
      final parts = <Uint8List>[];
      do {
        final length = _bytes.u16(at + 2);
        if (at + 4 + length > _bytes.length) return;
        parts.add(_bytes.part(at + 4, length));
        at += 4 + length;
      } while (at + 4 <= _bytes.length && _bytes.u16(at) == _Type.more);
      // Charts are parts inside of a sheet.
      if (type == _Type.begin) depth++;
      if (type == _Type.end && --depth <= 0) return;
      if (depth <= 1) yield (type: type, parts: parts);
    }
  }

  Workbook read() {
    var startsIn1904 = false;
    final sheets = <({int start, String name, bool isHidden})>[];
    for (final (:type, :parts) in _records(0)) {
      final data = parts.first;
      switch (type) {
        case _Type.password:
          throw const DamagedOfficeFileException('Protected with a password');
        case _Type.startsIn1904:
          startsIn1904 = data.u16(0) != 0;
        case _Type.font:
          _fonts.add((
            isBold: data.u16(6) >= 600,
            isItalic: data.u16(2) & 2 != 0,
            color: data.u16(4),
          ));
        case _Type.format:
          _formats[data.u16(0)] = _TextReader([data], 2).longText();
        case _Type.style:
          _styles.add(data);
        case _Type.palette:
          for (var i = 0; i < min(data.u16(0), 56); i++) {
            _palette[i] = Color.fromARGB(
              255,
              data[2 + 4 * i],
              data[3 + 4 * i],
              data[4 + 4 * i],
            );
          }
        // Not a chart or a macro.
        case _Type.sheet when data[5] == 0:
          sheets.add((
            start: data.u32(0),
            name: _TextReader([data], 6).shortText(),
            isHidden: data[4] & 3 != 0,
          ));
        case _Type.texts:
          final reader = _TextReader(parts, 8);
          _texts = [
            for (var i = data.u32(4); i > 0 && !reader.isAtEnd; i--)
              reader.longText(),
          ];
      }
    }
    return Workbook(
      [
        for (final sheet in sheets)
          _sheet(sheet.name, sheet.start, isHidden: sheet.isHidden),
      ],
      [for (final style in _styles) _style(style)],
      startsIn1904: startsIn1904,
    );
  }

  Sheet _sheet(String name, int start, {required bool isHidden}) {
    final cells = <int, Cell>{};
    final widths = <int, double>{};
    final merged = <CellRange>[];
    var rows = 0;
    var columns = 0;
    // A formula with a text stores it in the next record.
    ({int row, int column, int style})? waiting;
    void add(int row, int column, int style, Object? value) {
      cells[Sheet.key(row, column)] = Cell(value: value, style: style);
      if (value == null) return;
      rows = max(rows, row + 1);
      columns = max(columns, column + 1);
    }

    for (final (:type, :parts) in _records(start)) {
      final data = parts.first;
      void one(Object? value) =>
          add(data.u16(0), data.u16(2), data.u16(4), value);
      switch (type) {
        case _Type.number:
          one(data.f64(6));
        case _Type.shortNumber:
          one(_shortNumber(data.u32(6)));
        case _Type.sharedText:
          one(_texts.elementAtOrNull(data.u32(6)));
        case _Type.text:
          one(_TextReader(parts, 6).longText());
        case _Type.blank:
          one(null);
        case _Type.boolOrError:
          one(data[7] != 0 ? _error(data[6]) : data[6] != 0);
        case _Type.manyNumbers:
          for (var i = 0; 4 + 6 * i + 6 <= data.length - 2; i++) {
            final at = 4 + 6 * i;
            add(
              data.u16(0),
              data.u16(2) + i,
              data.u16(at),
              _shortNumber(data.u32(at + 2)),
            );
          }
        case _Type.manyBlanks:
          for (var i = 0; 4 + 2 * i + 2 <= data.length - 2; i++) {
            add(data.u16(0), data.u16(2) + i, data.u16(4 + 2 * i), null);
          }
        case _Type.formula:
          final isNumber = data.u16(12) != 0xFFFF;
          one(
            isNumber
                ? data.f64(6)
                : switch (data[6]) {
                    1 => data[8] != 0,
                    2 => _error(data[8]),
                    _ => null,
                  },
          );
          waiting = isNumber || data[6] != 0
              ? null
              : (row: data.u16(0), column: data.u16(2), style: data.u16(4));
        case _Type.formulaText:
          if (waiting case (:final row, :final column, :final style)) {
            add(row, column, style, _TextReader(parts, 0).longText());
          }
          waiting = null;
        case _Type.column:
          for (var i = data.u16(0); i <= min(data.u16(2), 255); i++) {
            widths[i] = data.u16(8) & 1 != 0 ? 0 : data.u16(4) / 256;
          }
        case _Type.merged:
          for (var i = 0; i < data.u16(0); i++) {
            merged.add((
              top: data.u16(2 + 8 * i),
              bottom: data.u16(4 + 8 * i),
              left: data.u16(6 + 8 * i),
              right: data.u16(8 + 8 * i),
            ));
          }
      }
    }
    return Sheet(
      name: name,
      part: '',
      cells: cells,
      rowCount: rows,
      columnCount: columns,
      columnWidths: widths,
      merged: merged,
      isHidden: isHidden,
    );
  }

  /// 30 bits: a whole number or the upper part of a double, maybe times 100.
  static num _shortNumber(int bits) {
    final num value;
    if (bits & 2 != 0) {
      value = bits.toSigned(32) >> 2;
    } else {
      value = (ByteData(8)..setUint32(0, bits & 0xFFFFFFFC)).getFloat64(0);
    }
    return bits & 1 != 0 ? value / 100 : value;
  }

  static CellError _error(int code) => CellError(switch (code) {
    0x00 => '#NULL!',
    0x07 => '#DIV/0!',
    0x0F => '#VALUE!',
    0x17 => '#REF!',
    0x1D => '#NAME?',
    0x24 => '#NUM!',
    _ => '#N/A',
  });

  CellStyle _style(Uint8List data) {
    final number = data.u16(0);
    // Excel never uses the number 4.
    final font = _fonts.elementAtOrNull(number > 4 ? number - 1 : number);
    final isSolid = data.u32(14) >> 26 == 1;
    return CellStyle(
      format: CellFormat.of(data.u16(2), _formats[data.u16(2)]),
      isBold: font?.isBold ?? false,
      isItalic: font?.isItalic ?? false,
      color: _color(font?.color),
      fill: isSolid ? _color(data.u16(18) & 0x7F) : null,
      align: switch (data[6] & 7) {
        1 => TextAlign.left,
        2 || 6 => TextAlign.center,
        3 => TextAlign.right,
        _ => null,
      },
    );
  }

  /// Null for the colors of the system.
  Color? _color(int? number) => switch (number) {
    null || >= 64 => null,
    // The first eight are there twice.
    < 8 => _palette[number],
    _ => _palette[number - 8],
  };
}

/// Texts of a record that may be cut at any letter by the next part.
class _TextReader {
  _TextReader(this._parts, this._at);

  final List<Uint8List> _parts;
  int _part = 0;
  int _at;

  bool get isAtEnd =>
      _part >= _parts.length ||
      (_part == _parts.length - 1 && _at >= _parts.last.length);

  void _enterNext() {
    while (_part < _parts.length - 1 && _at >= _parts[_part].length) {
      _at -= _parts[_part].length;
      _part++;
    }
  }

  int _byte() {
    _enterNext();
    return _parts[_part][_at++];
  }

  int _word() => _byte() | _byte() << 8;

  String shortText() => _text(_byte());

  String longText() => _text(_word());

  String _text(int length) {
    var flags = _byte();
    final runs = flags & 8 != 0 ? _word() : 0;
    final extra = flags & 4 != 0 ? _word() | _word() << 16 : 0;
    final codes = Uint16List(length);
    for (var i = 0; i < length; i++) {
      if (_at >= _parts[_part].length && _part < _parts.length - 1) {
        // The next part tells again how wide the letters are.
        _part++;
        _at = 0;
        flags = _byte();
      }
      codes[i] = flags & 1 != 0 ? _word() : _byte();
    }
    _at += 4 * runs + extra;
    _enterNext();
    return String.fromCharCodes(codes);
  }
}

const _defaultPalette = [
  Color(0xFF000000), Color(0xFFFFFFFF), Color(0xFFFF0000), Color(0xFF00FF00), //
  Color(0xFF0000FF), Color(0xFFFFFF00), Color(0xFFFF00FF), Color(0xFF00FFFF),
  Color(0xFF800000), Color(0xFF008000), Color(0xFF000080), Color(0xFF808000),
  Color(0xFF800080), Color(0xFF008080), Color(0xFFC0C0C0), Color(0xFF808080),
  Color(0xFF9999FF), Color(0xFF993366), Color(0xFFFFFFCC), Color(0xFFCCFFFF),
  Color(0xFF660066), Color(0xFFFF8080), Color(0xFF0066CC), Color(0xFFCCCCFF),
  Color(0xFF000080), Color(0xFFFF00FF), Color(0xFFFFFF00), Color(0xFF00FFFF),
  Color(0xFF800080), Color(0xFF800000), Color(0xFF008080), Color(0xFF0000FF),
  Color(0xFF00CCFF), Color(0xFFCCFFFF), Color(0xFFCCFFCC), Color(0xFFFFFF99),
  Color(0xFF99CCFF), Color(0xFFFF99CC), Color(0xFFCC99FF), Color(0xFFFFCC99),
  Color(0xFF3366FF), Color(0xFF33CCCC), Color(0xFF99CC00), Color(0xFFFFCC00),
  Color(0xFFFF9900), Color(0xFFFF6600), Color(0xFF666699), Color(0xFF969696),
  Color(0xFF003366), Color(0xFF339966), Color(0xFF003300), Color(0xFF333300),
  Color(0xFF993300), Color(0xFF993366), Color(0xFF333399), Color(0xFF333333),
];
