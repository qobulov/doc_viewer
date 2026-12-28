import 'package:flutter/painting.dart';

import 'cell_format.dart';
import 'cell_reference.dart';

/// An error that Excel shows in a cell, such as "#DIV/0!".
class CellError {
  const CellError(this.text);

  static const divisionByZero = CellError('#DIV/0!');
  static const value = CellError('#VALUE!');

  final String text;

  @override
  String toString() => text;

  @override
  bool operator ==(Object other) => other is CellError && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

class Workbook {
  const Workbook(this.sheets, this.styles, {required this.startsIn1904});

  final List<Sheet> sheets;
  final List<CellStyle> styles;

  /// Old Mac files count days from another date.
  final bool startsIn1904;

  Cell? cell(CellPlace place) =>
      sheets[place.sheet].cells[Sheet.key(place.row, place.column)];

  /// A place without a cell gets one as it would be made: with the format of
  /// its row or column.
  Cell cellOrNew(CellPlace place) =>
      cell(place) ??
      Cell(style: sheets[place.sheet].newStyle(place.row, place.column));

  CellStyle styleOf(Cell? cell) => cell != null && cell.style < styles.length
      ? styles[cell.style]
      : const CellStyle();
}

class Sheet {
  const Sheet({
    required this.name,
    required this.part,
    required this.cells,
    required this.rowCount,
    required this.columnCount,
    required this.columnWidths,
    required this.merged,
    this.isHidden = false,
    this.rowStyles = const {},
    this.columnStyles = const {},
    this.frozenRows = 0,
    this.frozenColumns = 0,
  });

  static const maxColumns = 16384;

  static const maxRows = 1048576;

  /// The table measures every row and column it has, so more than these would
  /// hang it. The cells after them stay in the file.
  static const maxShownRows = 200000;
  static const maxShownColumns = 2000;

  static int key(int row, int column) => row * maxColumns + column;

  static ({int row, int column}) placeOf(int key) =>
      (row: key ~/ maxColumns, column: key % maxColumns);

  final String name;
  final String part;
  final Map<int, Cell> cells;
  final int rowCount;
  final int columnCount;

  /// In characters, for the columns that have their own width.
  final Map<int, double> columnWidths;
  final List<CellRange> merged;
  final bool isHidden;

  /// The styles that whole rows and columns have.
  final Map<int, int> rowStyles;
  final Map<int, int> columnStyles;

  /// The first rows and columns, which stay while the rest is scrolled.
  final int frozenRows;
  final int frozenColumns;

  /// The style of a cell that is not in the file yet.
  int newStyle(int row, int column) =>
      rowStyles[row] ?? columnStyles[column] ?? 0;

  /// The merged area around a cell.
  CellRange? mergeAt(int row, int column) {
    for (final range in merged) {
      if (row >= range.top &&
          row <= range.bottom &&
          column >= range.left &&
          column <= range.right) {
        return range;
      }
    }
    return null;
  }
}

typedef CellRange = ({int top, int left, int bottom, int right});

class Cell {
  const Cell({this.value, this.formula, this.style = 0, this.isLocked = false});

  /// A [num], [String], [bool], [CellError] or null. For a formula it is the
  /// result that the last program stored.
  final Object? value;
  final String? formula;
  final int style;

  /// Part of an array formula, which can only be changed as a whole.
  final bool isLocked;
}

class CellStyle {
  const CellStyle({
    this.format = const CellFormat(),
    this.isBold = false,
    this.isItalic = false,
    this.color,
    this.fill,
    this.align,
    this.isNumber = false,
  });

  final CellFormat format;
  final bool isBold;
  final bool isItalic;
  final Color? color;
  final Color? fill;

  /// Null: numbers to the right, text to the left.
  final TextAlign? align;

  /// The text of the cell is a number or a date as another program showed it.
  final bool isNumber;
}
