import 'dart:isolate';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

import '../office_package.dart';
import '../xlsx/workbook.dart';
import 'odf_styles.dart';

/// Reads a table document of LibreOffice into what the viewer of XLSX shows.
Future<Workbook> readOds(String path) => Isolate.run(() async {
  final package = await OfficePackage.open(path, proof: 'content.xml');
  return _OdsReader(package, OdfStyles(package)).read();
});

class _OdsReader {
  _OdsReader(this._package, this._styles);

  final OfficePackage _package;
  final OdfStyles _styles;
  final _cellStyles = <CellStyle>[const CellStyle()];
  final _numbers = <(String?, bool), int>{};

  Workbook read() {
    final body = _package.xml('content.xml')!.rootElement.path(const [
      'body',
      'spreadsheet',
    ]);
    final sheets = [
      for (final table in body?.childrenNamed('table') ?? const <XmlElement>[])
        _sheet(table),
    ];
    if (sheets.isEmpty) {
      throw const DamagedOfficeFileException('There are no sheets');
    }
    return Workbook(sheets, _cellStyles, startsIn1904: false);
  }

  Sheet _sheet(XmlElement table) {
    final cells = <int, Cell>{};
    final merged = <CellRange>[];
    var row = 0, rowCount = 0, columnCount = 0;
    for (final element in table.descendantsNamed('table-row')) {
      final repeated = element.number('number-rows-repeated') ?? 1;
      final values = _row(element, row, merged);
      if (values.isNotEmpty) {
        // Programs fill the sheet to its end with empty rows, never with full.
        for (var i = 0; i < min(repeated, 10000); i++) {
          for (final (column, cell) in values) {
            cells[Sheet.key(row + i, column)] = cell;
          }
        }
        rowCount = row + min(repeated, 10000);
        columnCount = max(columnCount, values.last.$1 + 1);
      }
      row += repeated;
      if (row >= Sheet.maxRows) break;
    }
    return Sheet(
      name: table.attribute('name') ?? '',
      part: '',
      cells: cells,
      rowCount: rowCount,
      columnCount: columnCount,
      columnWidths: _widths(table),
      merged: merged,
      isHidden:
          _styles.setting(
            'table',
            table.attribute('style-name'),
            'table-properties',
            'display',
          ) ==
          'false',
    );
  }

  /// The cells of a row that have a value or a color.
  List<(int, Cell)> _row(XmlElement row, int number, List<CellRange> merged) {
    final result = <(int, Cell)>[];
    var column = 0;
    for (final element in row.childElements) {
      final repeated = element.number('number-columns-repeated') ?? 1;
      if (element.name.local == 'table-cell') {
        final (value, isRight) = _value(element);
        final style = _style(element.attribute('style-name'), isRight);
        if (value != null ||
            (_cellStyles[style].fill != null && repeated < 100)) {
          for (var i = 0; i < min(repeated, 1000); i++) {
            result.add((column + i, Cell(value: value, style: style)));
          }
        }
        final across = element.number('number-columns-spanned') ?? 1;
        final down = element.number('number-rows-spanned') ?? 1;
        if (across > 1 || down > 1) {
          merged.add((
            top: number,
            left: column,
            bottom: number + down - 1,
            right: column + across - 1,
          ));
        }
      }
      column += repeated;
      if (column >= Sheet.maxColumns) break;
    }
    return result;
  }

  /// A plain number, or the text that LibreOffice showed, for example a date.
  static (Object?, bool isRight) _value(XmlElement cell) {
    final text = cell
        .childrenNamed('p')
        .map((paragraph) => paragraph.innerText)
        .join('\n');
    final type = cell.attribute('value-type');
    if (type == null || type == 'string') {
      return (text.isEmpty ? null : text, false);
    }
    if (type == 'float') {
      final number = num.tryParse(cell.attribute('value') ?? '');
      // "007" and "1 234,50" say more than the number itself.
      final isPlain = num.tryParse(text.replaceAll(',', '.')) != null;
      if (number != null &&
          (text.isEmpty || isPlain && !text.startsWith('0'))) {
        return (number, true);
      }
    }
    return (text.isEmpty ? cell.attribute('value') : text, true);
  }

  int _style(String? name, bool isRight) =>
      _numbers[(name, isRight)] ??= _addStyle(name, isRight);

  int _addStyle(String? name, bool isRight) {
    final look = _styles.look('table-cell', name);
    final align = _styles.setting(
      'table-cell',
      name,
      'paragraph-properties',
      'text-align',
    );
    _cellStyles.add(
      CellStyle(
        isBold: look.bold ?? false,
        isItalic: look.italic ?? false,
        color: look.color,
        fill: odfColor(
          _styles.setting(
            'table-cell',
            name,
            'table-cell-properties',
            'background-color',
          ),
        ),
        align: align != null
            ? _styles.align('table-cell', name)
            : isRight
            ? TextAlign.right
            : null,
        isNumber: isRight,
      ),
    );
    return _cellStyles.length - 1;
  }

  Map<int, double> _widths(XmlElement table) {
    final result = <int, double>{};
    var column = 0;
    for (final element in table.descendantsNamed('table-column')) {
      final width = odfLength(
        _styles.setting(
          'table-column',
          element.attribute('style-name'),
          'table-column-properties',
          'column-width',
        ),
      );
      final repeated = element.number('number-columns-repeated') ?? 1;
      if (width != null && repeated < 1000) {
        for (var i = 0; i < repeated; i++) {
          // A character of the usual font is 5.25 points wide.
          result[column + i] = width / 5.25;
        }
      }
      column += repeated;
    }
    return result;
  }
}
